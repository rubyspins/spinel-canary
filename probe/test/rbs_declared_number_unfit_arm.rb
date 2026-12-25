# A call on a value of any class has an arm for each class, and each module,
# with a method of its name. One that declares a number cannot take a String,
# a Symbol or an object: its arm raises where it runs, and the others go on.
class Walls
  #: (Array[Integer]) -> void
  def initialize(list) = @list = list

  #: (Integer) -> Integer
  def [](round) = @list[round]
end

class Options
  def initialize(values) = @values = values
  def [](key) = @values[key]
end

class Hand
  def size = 13
end

module Dora
  #: (Integer, ?sanma: bool) -> Integer
  def self.of(tile, sanma: false) = sanma ? 0 : tile + 1
end

module Shape
  #: (Hand) -> Integer
  def self.of(hand) = hand.size
end

def refused
  yield
  "went on"
rescue TypeError
  "TypeError"
end

things = [Walls.new([1, 2, 3]), Options.new({limit: 5}), Dora, Shape, 7]
walls, options, dora, shape = things
puts walls[1]
puts walls[[2, "x"].first]
puts options[:limit]
puts refused { walls[:limit] }
puts dora.of(4)
puts shape.of(Hand.new)
puts refused { dora.of("4") }
puts refused { dora.of(Hand.new) }
