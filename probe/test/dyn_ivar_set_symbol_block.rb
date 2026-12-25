# instance_variable_set of a name made at run time writes its receiver's own
# class (and what inherits from it), so a Symbol it stores there is still
# sent by name where the variable is passed as a block.
class Holder
  attr_reader :hook
  def initialize = @hook = nil
  def put(name, value) = instance_variable_set(name, value)
  def run(list) = list.map(&@hook)
end
class Under < Holder
  def under(list) = list.map(&@hook)
end
class Apart
  attr_reader :hook
  def initialize(&block) = @hook = block
  def run(list) = list.map(&@hook)
end

name = "@" + ["ho", "ok"].join
h = Holder.new
h.put(name, ["up", "case"].join.to_sym)
p h.run(["a", "b"])
u = Under.new
u.put(name, ["cap", "italize"].join.to_sym)
p u.under(["ab", "cd"])
h.put(name, proc { |s| s * 2 })
p h.run(["a", "b"])

# set from outside, on a receiver of several classes
[Holder.new, Under.new].each do |o|
  o.instance_variable_set(name, ["rev", "erse"].join.to_sym)
  p o.run(["xy", "zw"])
end

# a class none of those writes reaches
a = Apart.new { |s| "<#{s}>" }
p a.run(["a", "b"])
class Copy
  def initialize = @hook = nil
  def take(other)
    other.instance_variables.each { |n| instance_variable_set(n, other.instance_variable_get(n)) }
  end
  def run(list) = list.map(&@hook)
end
c = Copy.new
c.take(a)
p c.run(["c"])
c.take(h.tap { |x| x.put(name, ["swap", "case"].join.to_sym) })
p c.run(["cD"])

# written in a block that runs on the object
class Entered
  def initialize(&block) = @entered = block
  def run(list) = list.map(&@entered)
end
e = Entered.new { |s| s * 2 }
p e.run(["a"])
e.instance_eval { @entered = ["up", "case"].join.to_sym }
p e.run(["a"])
