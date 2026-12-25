require "json"
module OrgEntry
  class Node
    attr_reader :title, :children
    def initialize(title)
      @title = title
      @children = []
    end
    def find_child(title)
      @children.find { |c| c.title == title }
    end
  end
  def self.collect(nodes)
    nodes.each { |node| Sense.new(node) }
  end
  class Sense
    [].freeze
    def initialize(node)
      ug_node = node.find_child('Ukrainian glosses')
      if ug_node
        p ug_node.children.filter_map { |child| child.title }
      end
    end
  end
end
root = OrgEntry::Node.new("root")
child = OrgEntry::Node.new("Ukrainian glosses")
child.children << OrgEntry::Node.new("Leaf")
root.children << child
OrgEntry.collect([root])
