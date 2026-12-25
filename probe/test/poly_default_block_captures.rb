# sum(init) { } and fetch(key) { } on a value of no known class, beside a class with a method of the name: the block
# is run as a proc, so what it reads and writes outside of itself needs a cell.
class Dataset
  def sum(column) = "SUM(#{column})"
  def fetch(key) = "row #{key}"
end

class Card
  attr_reader :sum

  def initialize(sum)
    @sum = sum
  end
end

def total(values, scale) = values.sum(0.0) { |value| value * scale }
def found(values, key, scale) = values.fetch(key) { |missing| missing * scale }

def counted(values)
  seen = 0
  answer = values.sum(10) do |value|
    seen += 1
    value
  end
  [answer, seen]
end

def first_big(values, limit)
  values.sum(0) { |value| value > limit ? (return value) : value }
end

things = [[1.5, 2.0], Dataset.new, {1 => 2}, [1, 5, 9], Card.new(3)]
p things[1].sum("x")
p things[1].fetch("x")
p things[4].sum
p total(things[0], 2.0)
p found(things[0], 9, 2)
p found(things[2], 1, 3)
p found(things[2], 4, 3)
p counted(things[3])
p first_big(things[3], 4)
p first_big(things[3], 40)
