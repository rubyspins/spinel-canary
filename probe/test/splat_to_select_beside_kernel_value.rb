# A call of one of Kernel's functions' names on a receiver known only at run
# time, in a program that reads Kernel as a value: where the splat turns out
# empty, Kernel takes no such count. That is its ArgumentError when the
# receiver is Kernel, not a refusal of the whole program, whose own class
# takes the call.
class Rows
  def initialize(columns = []) = @columns = columns
  def select(*columns) = Rows.new(@columns + columns)
  def names = @columns
end
class Records
  def initialize(rows) = @rows = rows
  def select(*columns) = @rows.select(*columns)
end
class Base
  def self.rows = raise(NotImplementedError, "rows")
  def self.records = Records.new(rows)
end
class Book < Base
  def self.rows = ROWS["books"]
end
ROWS = { "books" => Rows.new, "count" => 1 }
p Book.records.select(:id, :title).names
p Book.records.select.names

def pick(receiver, *columns) = receiver.select(*columns)
p pick(Rows.new, 1).names
begin
  pick(Kernel)
rescue ArgumentError => e
  puts e.message
end
