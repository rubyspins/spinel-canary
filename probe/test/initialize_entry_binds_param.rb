# A class body that calls something ahead of its `initialize` may not have
# run the def when a method of an earlier class builds an instance, so `new`
# goes through an entry that tests for it. The entry hands its arguments on to
# the `initialize` as written, whose parameters take their types: filter_map,
# a method written in Ruby, is compiled for the Array it is called on.
require "json"

class Branch
  attr_reader :name, :twigs

  def initialize(name, twigs = [])
    @name = name
    @twigs = twigs
  end

  def twig(name) = @twigs.find { |t| t.name == name }
end

class Tree
  def initialize(branches)
    @crowns = branches.map { |branch| Crown.new(branch) }
  end

  def leaves = @crowns.map(&:leaves)
end

class Crown
  KIND = "crown".freeze
  attr_reader :leaves

  def initialize(branch)
    top = branch.twig("top")
    @leaves = top ? top.twigs.filter_map { |t| t.name if t.name.start_with?("leaf") } : []
  end
end

top = Branch.new("top", [Branch.new("leaf 1"), Branch.new("bud"), Branch.new("leaf 2")])
p Tree.new([Branch.new("oak", [top]), Branch.new("elm")]).leaves
puts JSON.generate(Crown::KIND => 1)
