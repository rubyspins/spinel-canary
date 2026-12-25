# A name kept in an instance variable and sent later is cut to the methods with
# its literal ending ("#{s}?") only where every String the variable can hold is
# seen (dsend_ends). Each class here gets one past what its `new` calls spell.
class Door
  def open? = "open?"
  def open = "open"
  def shut! = "shut!"
end
def ask(s) = "#{s}?"
def bang(s) = "#{s}!"

# keywords beside the name are no argument too many
class Keyed
  def initialize(name, times: 1)
    @keyed = name
    @times = times
  end
  def run = Door.new.public_send(@keyed) * @times
end
p Keyed.new(ask("open")).run, Keyed.new(bang("shut"), times: 2).run

# written in a block that runs on the object
class Entered
  def initialize(name) = @entered = name
  def run = Door.new.public_send(@entered)
end
e = Entered.new(ask("open"))
p e.run
e.instance_eval { @entered = bang("shut") }
p e.run
es = [Entered.new(ask("open")), Entered.new(ask("open"))]
es.each { |x| x.instance_exec(bang("shut")) { |v| @entered = v } }
p es.map(&:run)

# changed in place through the value of the write
class Grown
  def initialize(s) = (@grown = "#{s}n") << "?"
  def run = Door.new.public_send(@grown)
end
p Grown.new("ope").run
class Given
  def set(s) = @given = "#{s}n"
  def run = Door.new.public_send(@given)
end
g = Given.new
g.set("ope") << "?"
p g.run

# changed on the way to `new` by the class's own, or an extended module's
class Made
  def self.new(name) = super("#{name}!")
  def initialize(name) = @made = name
  def run = Door.new.public_send(@made)
end
p Made.new("shut").run
module Louder
  def new(name) = super("#{name}!")
end
class Loud
  extend Louder
  def initialize(name) = @loud = name
  def run = Door.new.public_send(@loud)
end
p Loud.new("shut").run

# written by a module's method, and by a subclass
module Again
  def again = @mixed = bang("shut")
end
class Mixed
  include Again
  def initialize(name) = @mixed = name
  def run = Door.new.public_send(@mixed)
end
m = Mixed.new(ask("open"))
p m.run
m.again
p m.run
class Base
  def initialize(name) = @base = name
  def run = Door.new.public_send(@base)
end
class Sub < Base
  def turn = @base = bang("shut")
end
s = Sub.new(ask("open"))
s.turn
p s.run
