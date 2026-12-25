# json makes a value of the class given as decimal_class, whatever class that
# is. A program that never names the option must keep the types of its own
# one-argument initializes. The Makefile's infer-test looks for the warnings.
require "json"

class Counts
  def initialize(list)
    @list = list + [0, 0]
  end

  def total = @list[0] + @list[1]
end

puts Counts.new([1, 2, 3]).total
puts JSON.generate({"a" => [1]})
puts JSON.parse('{"a":1.5}', symbolize_names: true)[:a]
