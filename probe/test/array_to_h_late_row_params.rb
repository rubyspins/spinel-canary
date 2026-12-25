require "json"
module OrgEntry
  class Node
    attr_reader :title, :children, :rows
    def initialize(title)
      @title = title
      @children = []
      @rows = []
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
        p ug_node.rows.to_h { |id, pos, term| [[id, pos], term] }
      end
    end
  end
end
root = OrgEntry::Node.new("root")
child = OrgEntry::Node.new("Ukrainian glosses")
child.rows << [1, 2, "кодзай"]
root.children << child
OrgEntry.collect([root])
