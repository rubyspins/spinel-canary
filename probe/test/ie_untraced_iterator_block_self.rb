# In a block that an instance_exec runs where no trace reaches its literal, a
# block an iterator runs (`each`, `times`, `map`) keeps that self: `self`, a
# bare call to the bound object's method, with a block or without, and an
# explicit `self.` call there are the bound object's. A method of the program
# named `each` that takes a block does not change that for a literal receiver.
class Target
  def initialize(v) = @v = v

  def to(want)
    if @v.is_a?(Proc)
      begin
        @v.call
        puts "no raise"
      rescue => e
        puts(e.class == want ? "raised #{e.class}: #{e.message}" : "wrong #{e.class}")
      end
    else
      puts(@v.is_a?(want) ? "value #{@v}" : "not #{want}: #{@v}")
    end
  end
end

class Example
  def initialize(n) = @n = n
  def expect(actual = nil, &block) = Target.new(block || actual)
  def name = "example #{@n}"
end

class Bag
  def initialize(xs) = @xs = xs
  def each(&block) = @xs.each(&block)
end

EXAMPLES = []
def it(&b) = EXAMPLES << b
it { [1, 2].each { |x| expect(x).to(Integer) } }
it { [3].each { |x| self.expect(x).to(Integer) } }
it { [ArgumentError, KeyError].each { |k| expect { raise k, "boom" }.to(k) } }
it { 2.times { |i| puts "#{name} #{i} #{self.class}" } }
it { { a: 1 }.each { |k, v| puts "#{k}=#{v} in #{name}" } }
it { (1..2).map { |i| [i].each { |j| expect(j).to(Integer) } } }
Bag.new(["bag"]).each { |x| puts x }
EXAMPLES.each_with_index { |b, i| Example.new(i).instance_exec(&b) }
