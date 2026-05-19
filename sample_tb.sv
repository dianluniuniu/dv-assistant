```systemverilog
interface counter_if(input logic clk);
    logic rst_n;
    logic en;
    logic [7:0] count;
    
    clocking driver_cb @(posedge clk);
        default input #1 output #1;
        output rst_n;
        output en;
        input count;
    endclocking
    
    clocking monitor_cb @(posedge clk);
        default input #1;
        input rst_n;
        input en;
        input count;
    endclocking
    
    modport driver_mp(clocking driver_cb);
    modport monitor_mp(clocking monitor_cb);
    
    property reset_check;
        @(posedge clk) !rst_n |=> count == 8'h00;
    endproperty
    
    property overflow_check;
        @(posedge clk) (rst_n && en && count == 8'hFF) |=> count == 8'h00;
    endproperty
    
    property increment_check;
        @(posedge clk) (rst_n && en && count != 8'hFF) |=> count == $past(count) + 1;
    endproperty
    
    property hold_check;
        @(posedge clk) (rst_n && !en) |=> count == $past(count);
    endproperty
    
    assert property(reset_check) else $error("Reset check failed");
    assert property(overflow_check) else $error("Overflow check failed");
    assert property(increment_check) else $error("Increment check failed");
    assert property(hold_check) else $error("Hold check failed");
    
endinterface

class counter_seq_item extends uvm_sequence_item;
    rand bit rst_n;
    rand bit en;
    logic [7:0] count;
    
    `uvm_object_utils_begin(counter_seq_item)
        `uvm_field_int(rst_n, UVM_ALL_ON)
        `uvm_field_int(en, UVM_ALL_ON)
        `uvm_field_int(count, UVM_ALL_ON)
    `uvm_object_utils_end
    
    constraint rst_n_c {
        rst_n dist {1 := 95, 0 := 5};
    }
    
    constraint en_c {
        en dist {1 := 70, 0 := 30};
    }
    
    function new(string name = "counter_seq_item");
        super.new(name);
    endfunction
    
endclass

class counter_driver extends uvm_driver #(counter_seq_item);
    `uvm_component_utils(counter_driver)
    
    virtual counter_if vif;
    
    function new(string name = "counter_driver", uvm_component parent = null);
        super.new(name, parent);
    endfunction
    
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual counter_if)::get(this, "", "vif", vif))
            `uvm_fatal("NO_VIF", "Virtual interface not set")
    endfunction
    
    virtual task run_phase(uvm_phase phase);
        counter_seq_item item;
        
        vif.rst_n <= 0;
        vif.en <= 0;
        
        forever begin
            seq_item_port.get_next_item(item);
            drive_item(item);
            seq_item_port.item_done();
        end
    endtask
    
    virtual task drive_item(counter_seq_item item);
        @(vif.driver_cb);
        vif.driver_cb.rst_n <= item.rst_n;
        vif.driver_cb.en <= item.en;
    endtask
    
endclass

class counter_monitor extends uvm_monitor;
    `uvm_component_utils(counter_monitor)
    
    virtual counter_if vif;
    uvm_analysis_port #(counter_seq_item) item_collected_port;
    
    function new(string name = "counter_monitor", uvm_component parent = null);
        super.new(name, parent);
        item_collected_port = new("item_collected_port", this);
    endfunction
    
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        if(!uvm_config_db#(virtual counter_if)::get(this, "", "vif", vif))
            `uvm_fatal("NO_VIF", "Virtual interface not set")
    endfunction
    
    virtual task run_phase(uvm_phase phase);
        counter_seq_item item;
        
        forever begin
            item = counter_seq_item::type_id::create("item");
            @(vif.monitor_cb);
            item.rst_n = vif.monitor_cb.rst_n;
            item.en = vif.monitor_cb.en;
            item.count = vif.monitor_cb.count;
            item_collected_port.write(item);
        end
    endtask
    
endclass

class counter_scoreboard extends uvm_scoreboard;
    `uvm_component_utils(counter_scoreboard)
    
    uvm_analysis_imp #(counter_seq_item, counter_scoreboard) item_collected_export;
    
    logic [7:0] ref_count;
    int match_count;
    int mismatch_count;
    
    function new(string name = "counter_scoreboard", uvm_component parent = null);
        super.new(name, parent);
        item_collected_export = new("item_collected_export", this);
    endfunction
    
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        ref_count = 8'h00;
        match_count = 0;
        mismatch_count = 0;
    endfunction
    
    virtual function void write(counter_seq_item item);
        if(item.count == ref_count) begin
            match_count++;
            `uvm_info("SCOREBOARD", $sformatf("MATCH: count=%0h, expected=%0h", item.count, ref_count), UVM_MEDIUM)
        end else begin
            mismatch_count++;
            `uvm_error("SCOREBOARD", $sformatf("MISMATCH: count=%0h, expected=%0h", item.count, ref_count))
        end
        
        update_reference_model(item);
    endfunction
    
    virtual function void update_reference_model(counter_seq_item item);
        if(!item.rst_n) begin
            ref_count = 8'h00;
        end else if(item.en) begin
            ref_count = ref_count + 1;
        end
    endfunction
    
    virtual function void report_phase(uvm_phase phase);
        super.report_phase(phase);
        `uvm_info("SCOREBOARD", $sformatf("Match Count: %0d", match_count), UVM_LOW)
        `uvm_info("SCOREBOARD", $sformatf("Mismatch Count: %0d", mismatch_count), UVM_LOW)
    endfunction
    
endclass

class counter_agent extends uvm_agent;
    `uvm_component_utils(counter_agent)
    
    counter_driver driver;
    counter_monitor monitor;
    uvm_sequencer #(counter_seq_item) sequencer;
    
    function new(string name = "counter_agent", uvm_component parent = null);
        super.new(name, parent);
    endfunction
    
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        
        if(get_is_active() == UVM_ACTIVE) begin
            driver = counter_driver::type_id::create("driver", this);
            sequencer = uvm_sequencer#(counter_seq_item)::type_id::create("sequencer", this);
        end
        
        monitor = counter_monitor::type_id::create("monitor", this);
    endfunction
    
    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        if(get_is_active() == UVM_ACTIVE) begin
            driver.seq_item_port.connect(sequencer.seq_item_export);
        end
    endfunction
    
endclass

class counter_env extends uvm_env;
    `uvm_component_utils(counter_env)
    
    counter_agent agent;
    counter_scoreboard scoreboard;
    
    function new(string name = "counter_env", uvm_component parent = null);
        super.new(name, parent);
    endfunction
    
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        agent = counter_agent::type_id::create("agent", this);
        scoreboard = counter_scoreboard::type_id::create("scoreboard", this);
    endfunction
    
    virtual function void connect_phase(uvm_phase phase);
        super.connect_phase(phase);
        agent.monitor.item_collected_port.connect(scoreboard.item_collected_export);
    endfunction
    
endclass

class reset_sequence extends uvm_sequence #(counter_seq_item);
    `uvm_object_utils(reset_sequence)
    
    function new(string name = "reset_sequence");
        super.new(name);
    endfunction
    
    virtual task body();
        counter_seq_item item;
        
        repeat(5) begin
            item = counter_seq_item::type_id::create("item");
            start_item(item);
            assert(item.randomize() with {rst_n == 0;});
            finish_item(item);
        end
    endtask
    
endclass

class random_sequence extends uvm_sequence #(counter_seq_item);
    `uvm_object_utils(random_sequence)
    
    function new(string name = "random_sequence");
        super.new(name);
    endfunction
    
    virtual task body();
        counter_seq_item item;
        
        repeat(100) begin
            item = counter_seq_item::type_id::create("item");
            start_item(item);
            assert(item.randomize());
            finish_item(item);
        end
    endtask
    
endclass

class overflow_sequence extends uvm_sequence #(counter_seq_item);
    `uvm_object_utils(overflow_sequence)
    
    function new(string name = "overflow_sequence");
        super.new(name);
    endfunction
    
    virtual task body();
        counter_seq_item item;
        
        item = counter_seq_item::type_id::create("item");
        start_item(item);
        assert(item.randomize() with {rst_n == 1; en == 1;});
        finish_item(item);
        
        repeat(260) begin
            item = counter_seq_item::type_id::create("item");
            start_item(item);
            assert(item.randomize() with {rst_n == 1; en == 1;});
            finish_item(item);
        end
    endtask
    
endclass

class counter_base_test extends uvm_test;
    `uvm_component_utils(counter_base_test)
    
    counter_env env;
    
    function new(string name = "counter_base_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction
    
    virtual function void build_phase(uvm_phase phase);
        super.build_phase(phase);
        env = counter_env::type_id::create("env", this);
    endfunction
    
    virtual task run_phase(uvm_phase phase);
        reset_sequence reset_seq;
        
        phase.raise_objection(this);
        
        reset_seq = reset_sequence::type_id::create("reset_seq");
        reset_seq.start(env.agent.sequencer);
        
        #100;
        
        phase.drop_objection(this);
    endtask
    
endclass

class overflow_test extends counter_base_test;
    `uvm_component_utils(overflow_test)
    
    function new(string name = "overflow_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction
    
    virtual task run_phase(uvm_phase phase);
        reset_sequence reset_seq;
        overflow_sequence ovf_seq;
        
        phase.raise_objection(this);
        
        reset_seq = reset_sequence::type_id::create("reset_seq");
        reset_seq.start(env.agent.sequencer);
        
        ovf_seq = overflow_sequence::type_id::create("ovf_seq");
        ovf_seq.start(env.agent.sequencer);
        
        #100;
        
        phase.drop_objection(this);
    endtask
    
endclass

class reset_test extends counter_base_test;
    `uvm_component_utils(reset_test)
    
    function new(string name = "reset_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction
    
    virtual task run_phase(uvm_phase phase);
        reset_sequence reset_seq;
        random_sequence rand_seq;
        
        phase.raise_objection(this);
        
        repeat(5) begin
            reset_seq = reset_sequence::type_id::create("reset_seq");
            reset_seq.start(env.agent.sequencer);
            
            rand_seq = random_sequence::type_id::create("rand_seq");
            rand_seq.start(env.agent.sequencer);
        end
        
        #100;
        
        phase.drop_objection(this);
    endtask
    
endclass

class random_test extends counter_base_test;
    `uvm_component_utils(random_test)
    
    function new(string name = "random_test", uvm_component parent = null);
        super.new(name, parent);
    endfunction
    
    virtual task run_phase(uvm_phase phase);
        reset_sequence reset_seq;
        random_sequence rand_seq;
        
        phase.raise_objection(this);
        
        reset_seq = reset_sequence::type_id::create("reset_seq");
        reset_seq.start(env.agent.sequencer);
        
        rand_seq = random_sequence::type_id::create("rand_seq");
        rand_seq.start(env.agent.sequencer);
        
        #100;
        
        phase.drop_objection(this);
    endtask
    
endclass

module tb_top;
    logic clk;
    
    counter_if vif(clk);
    
    counter dut (
        .clk(clk),
        .rst_n(vif.rst_n),
        .en(vif.en),
        .count(vif.count)
    );
    
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end
    
    initial begin
        uvm_config_db#(virtual counter_if)::set(null, "*", "vif", vif);
        run_test();
    end
    
    initial begin
        $dumpfile("dump.vcd");
        $dumpvars(0, tb_top);
    end
    
endmodule
```