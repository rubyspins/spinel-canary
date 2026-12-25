levels = [["newcomer", 0], ["member", 5], ["trusted", 25]].freeze
p levels.rindex { |_, threshold| 6 >= threshold }
p levels.index { |_, threshold| threshold == 5 }
p levels.rindex { |*rows| rows.first[1] == 5 }
p levels.rindex { |name, threshold = 100| name == "member" && threshold == 5 }
p levels.rindex { |(name, threshold)| name == "member" && threshold == 5 }
