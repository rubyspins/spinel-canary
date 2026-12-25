# A `new` on a class the program does not name may build any class with room
# for its arguments. A class whose initialize has a signature keeps the types
# it declares, and still takes the call when the arguments fit. The Makefile's
# infer-test looks for the warnings.
class Suit
  #: (Array[Integer], Array[Integer], pairs: Integer) -> void
  def initialize(readings, beside, pairs:)
    @readings = readings
    @beside = beside
    @pairs = pairs
  end

  #: () -> Integer
  def total = @readings.sum + @beside.sum + @pairs
end

class Point
  #: (Integer, Integer) -> void
  def initialize(x, y)
    @x = x
    @y = y
  end

  def to_s = "#{@x},#{@y}"
end

class Failure
  def initialize(message, response)
    @message = message
    @response = response
  end

  def to_s = "#{@message} #{@response.inspect}"
end

KINDS = {"point" => Point, "failure" => Failure}

def build(kind, first, second) = KINDS.fetch(kind).new(first, second)

puts Suit.new([1, 2], [3], pairs: 4).total
puts Point.new(1, 2)
puts build("point", [5, "x"].first, 6)
puts build("failure", "not found", {"a" => 1})
begin
  build("point", "one", 2).to_s
  puts "built"
rescue TypeError
  puts "TypeError"
end
