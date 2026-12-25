# A block given to a method of Object that answers a new String, on a receiver
# whose class only the run knows and on ones it knows.
class Object
  def nest(label, &block) = "top #{label} #{block.call}"
  def wrap = "<#{yield}>"
end
class Ex
  def nest(label, &block) = "own #{label} #{block.call}"
end
[Ex.new, 3, "s", nil].each do |x|
  puts x.nest("a") { "x" }
  s = x.wrap { "y" }
  s << "!"
  puts s, s.size
end
puts 3.nest("b") { "y" }, "q".wrap { 1 }, :sym.wrap { 2 }, [1].wrap { 3 }, nil.wrap { 4 }, 2.5.wrap { 5 }
t = 3.wrap { "z" }
t << "?"
puts t
h = { 3.nest("k") { "v" } => 7.wrap { 8 }.upcase }
p h
