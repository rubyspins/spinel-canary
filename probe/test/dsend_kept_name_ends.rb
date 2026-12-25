# A name built in one method and kept in an instance variable is sent later:
# the send takes the methods its literal ends can spell, and still every
# method where something else may write or change the name.
class Predicate
  def initialize(name, predicate, args)
    @name = name
    @predicate = predicate
    @args = args
  end

  def matches?(actual)
    actual.public_send(@predicate, *@args) ? true : false
  end
end

class Example
  def method_missing(name, *args)
    predicate = predicate_of(name.to_s)
    return super unless predicate

    Predicate.new(name.to_s, predicate, args)
  end

  def respond_to_missing?(name, include_private = false) = !predicate_of(name.to_s).nil? || super

  def predicate_of(name)
    if name.start_with?("be_")
      "#{name[3..]}?"
    elsif name.start_with?("have_")
      "has_#{name[5..]}?"
    end
  end
end

class Account
  def initialize(open) = @open = open
  def open? = @open
  def has_owner?(who) = who == "ann"
  def older_than?(a, b) = a > b
  def open = "not a predicate"
end

ex = Example.new
[Account.new(true), Account.new(false)].each do |a|
  p ex.be_open.matches?(a)
  p ex.have_owner("ann").matches?(a)
  p ex.have_owner("bob").matches?(a)
  p ex.be_older_than(3, 2).matches?(a)
end
begin
  ex.be_missing.matches?(Account.new(true))
rescue NoMethodError => e
  puts e.message[/undefined method '[^']+'/]
end
begin
  ex.unknown
rescue NoMethodError => e
  puts e.message[/undefined method '[^']+'/]
end

# the kept name changed in place: any method
class Changed
  def initialize(stem) = @call = stem
  def grow(more) = @call << more
  def run(on) = on.public_send(@call)
end
c = Changed.new("op#{"en"}?")
p c.run(Account.new(true))
c = Changed.new(+"#{"op"}e")
c.grow("n")
p c.run(Account.new(true))

# the local it was kept from changed afterwards
class Later
  def initialize(call) = @call = call
  def run(on) = on.public_send(@call)
end
stem = +"#{"up"}cas"
later = Later.new(stem)
stem << "e"
p later.run("abc")

# passed on by a list and by a subclass
class Listed
  def initialize(call) = @call = call
  def run(on) = on.public_send(@call)
end
class Under < Listed
  def initialize(stem) = super("#{stem}size")
end
p Listed.new("#{"em"}pty?").run([]), Under.new("").run([1, 2]), Listed.new(*["leng" + "th"]).run([3])

# written by its writer, and by name
class Written
  attr_writer :call
  def initialize = @call = "#{"emp"}ty?"
  def run(on) = on.public_send(@call)
end
w = Written.new
p w.run([])
w.call = ["la", "st"].join
p w.run([7, 8])
class Named
  def initialize = @call = "#{"emp"}ty?"
  def take(name, v) = instance_variable_set(name, v)
  def run(on) = on.public_send(@call)
end
n = Named.new
p n.run([])
n.take(["@ca", "ll"].join, ["su", "m"].join)
p n.run([7, 8])

# handed on by a subclass's own initialize call, and by a `new` on a class the run picks
class Kept
  def initialize(call, *more)
    @call = call
    @more = more
  end

  def run(on) = on.public_send(@call, *@more)
end
class Over < Kept
  def initialize(a) = super("#{a}_owner?", "ann")
end
p Kept.new("#{"op"}en?").run(Account.new(true)), Over.new("has").run(Account.new(true))
[Kept, Over].each { |k| p k.new(["o", "pen"].join).run(Account.new(true)) if k == Kept }
p [["older_th", "an?"].join].map { |n| Kept.new(n, 4, 3) }.first.run(Account.new(true))
make = Kept.method(:new)
p make.call(["op", "en"].join).run(Account.new(true))

# read out and changed through its reader, or as an argument
class Open
  attr_reader :call
  def initialize = @call = +"#{"op"}en"
  def run(on) = on.public_send(@call)
end
o = Open.new
p o.run(Account.new(true))
o.call << "?"
p o.run(Account.new(true))
def more(s) = s << "?"
class Lent
  def initialize = @call = +"#{"op"}en"
  def lend = more(@call)
  def run(on) = on.public_send(@call)
end
l = Lent.new
p l.run(Account.new(false))
l.lend
p l.run(Account.new(false))
