# TODO(set the period to the fastest clock where timing was met in YOUR runs, then update the README table)
# Internal register-to-register timing only: the module is synthesized out of context,
# so input/output delays are not constrained.
create_clock -period 2.000 -name clk [get_ports clk]
