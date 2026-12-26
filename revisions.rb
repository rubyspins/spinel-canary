require "json"
require "open3"
require_relative "matrix"

module Canary
  OS = %w[ubuntu-24.04 ubuntu-24.04-arm]
  RELEASE = /\A\d{4}(?:\.\d+)+\z/
  HISTORY = {
    "spinoff"=>"38e8d6783ab37c544b110a388ae5197410fbb639",
    "spin-jobs"=>"aedfd466d10bdb5f5e9a7ea5cd46268f53e6f5ae",
    "spin-road"=>"53d603ce451c664ccfcb0a541dbc1ff4f6f33de5"
  }
  def self.capture(*cmd)
    out, status = Open3.capture2(*cmd)
    raise "#{cmd.first} failed" unless status.success?
    out.strip
  end

  def self.revision(repo, ref = "HEAD")
    raise "invalid revision" unless /\A(?:HEAD|edge|[a-f0-9]{7,40})\z/.match?(ref) || RELEASE.match?(ref)
    sha = capture("gh", "api", "repos/#{repo}/commits/#{ref}", "--jq", ".sha")
    raise "invalid commit" unless SHA.match?(sha)
    sha
  end

  # What one run tests. spinel is a commit or branch of rubyspins/spinel, or a matz/spinel
  # release. upstream, a matz/spinel commit, is merged into it first. gems maps projects to
  # commits other than their default branch's.
  def self.snapshot(spinel: "edge", upstream: "", channel: "edge", gems: {})
    names = channel(channel)
    raise "unknown project" unless (gems.keys - GEMS.keys).empty?
    release = spinel.match?(RELEASE)
    raise "a release takes no upstream" if release && !upstream.empty?
    snapshot = {"repository" => release ? "matz/spinel" : "rubyspins/spinel"}
    snapshot["fork"] = revision(snapshot["repository"], spinel)
    snapshot["upstream"] = revision("matz/spinel", upstream) unless upstream.empty?
    snapshot["gems"] = names.to_h { |n| [n, gems[n] || revision("rubyspins/#{n}")] }
    snapshot
  end

  # Identical commit IDs on both build hosts.
  def self.merge(fork, upstream)
    return fork unless upstream && !system("git", "merge-base", "--is-ancestor", upstream, fork)
    output, status = Open3.capture2("git", "merge-tree", "--write-tree", fork, upstream)
    if status.exitstatus == 1
      raise Conflict, output.lines.grep(/^CONFLICT/).join
    end
    raise "merge-tree failed" unless status.success?
    tree = output.lines.first.strip
    date = capture("git", "show", "-s", "--format=%cI", upstream)
    env = {}
    %w[AUTHOR COMMITTER].each do |role|
      env["GIT_#{role}_DATE"] = date
      env["GIT_#{role}_NAME"] = "RubySpins"
      env["GIT_#{role}_EMAIL"] = "github-actions[bot]@users.noreply.github.com"
    end
    capture(env, "git", "commit-tree", tree, "-p", fork, "-p", upstream,
            "-m", "Merge matz/spinel through #{upstream[0,10]}")
  end
  class Conflict < StandardError; end
end
