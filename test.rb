require "open3"
require "minitest/autorun"
require "tmpdir"
require "fileutils"
require_relative "matrix"

class MatrixTest < Minitest::Test
  def test_inventory
    assert_equal 19, Canary::GEMS.size
    assert_equal %w[spin-cast spin-jobs spin-road spin-shogi spin-turbo spinoff], Canary.channel("edge").sort
    assert_equal Canary::GEMS.keys, Canary.channel("all")
    assert_raises(RuntimeError) { Canary.channel("oops") }
    assert_raises(RuntimeError) { Canary.validate("spin-bad" => { "checks" => ["test"] }) }
    assert_raises(KeyError) { Canary.validate("spin-bad" => { "channel" => "edge", "checks" => ["test"], "pin" => "oops" }) }
    assert_nil Canary.repin("spin-react", ".", "a" * 40)
  end

  def test_unique_pin
    { "spin-road" => '  SPINEL = "SHA"', "spin-campfire" => "SPINEL_REV=SHA" }.each do |repo, line|
      Dir.mktmpdir do |dir|
        path = File.join(dir, Canary::PINS.fetch(Canary::GEMS[repo]["pin"]).first)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, line.sub("SHA", "a" * 40))
        Canary.repin(repo, dir, "b" * 40)
        assert_equal line.sub("SHA", "b" * 40), File.read(path)
        File.write(path, (File.read(path) + "\n") * 2)
        assert_raises(RuntimeError) { Canary.repin(repo, dir, "c" * 40) }
      end
    end
  end
end

require_relative "revisions"
class RevisionTest < Minitest::Test
  def snapshot(**options)
    canary = Canary.dup
    canary.define_singleton_method(:revision) { |repo, ref = "HEAD"| "#{repo}@#{ref}" }
    canary.snapshot(**options)
  end

  def test_snapshot
    edge = snapshot(gems: { "spinoff" => "c" * 40 })
    assert_equal ["rubyspins/spinel", "rubyspins/spinel@edge"], edge.values_at("repository", "fork")
    refute edge.key?("upstream")
    assert_equal "c" * 40, edge["gems"]["spinoff"]
    assert_equal "rubyspins/spin-jobs@HEAD", edge["gems"]["spin-jobs"]
    release = snapshot(spinel: "2026.12.22.1", channel: "stable")
    assert_equal "matz/spinel@2026.12.22.1", release["fork"]
    assert_equal Canary.channel("stable"), release["gems"].keys
    assert_equal "matz/spinel@#{"b" * 40}", snapshot(spinel: "a" * 40, upstream: "b" * 40)["upstream"]
    assert_raises(RuntimeError) { snapshot(spinel: "2026.12.22.1", upstream: "b" * 40) }
    assert_raises(RuntimeError) { snapshot(gems: { "other" => "c" * 40 }) }
  end

  def test_only_known_refs = assert_raises(RuntimeError) { Canary.revision("rubyspins/spinel", "main; rm") }

  def test_merge
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        git = ->(*args) { Canary.capture("git", *args) }
        git.call("init", "-q")
        git.call("config", "user.name", "Test")
        git.call("config", "user.email", "test@example.org")
        commit = lambda do |file, value|
          File.write(file, value)
          git.call("add", file)
          git.call("commit", "-qm", value)
          git.call("rev-parse", "HEAD")
        end
        base = commit.call("a", "base")
        fork = commit.call("a", "fork")
        git.call("checkout", "-q", base)
        good = commit.call("b", "other")
        merged = Canary.merge(fork, good)
        assert_equal merged, Canary.merge(fork, good)
        assert_equal fork, Canary.merge(fork, base)
        assert_equal "#{fork} #{good}", git.call("show", "-s", "--format=%P", merged)
        bad = commit.call("a", "different")
        assert_raises(Canary::Conflict) { Canary.merge(fork, bad) }
        assert_equal bad, git.call("rev-parse", "HEAD")
      end
    end
  end
end

require_relative "build"
class BuildTest < Minitest::Test
  def test_sources
    fork = "a" * 40
    upstream = "b" * 40
    assert_equal [["rubyspins/spinel", fork]], Canary.sources({ "fork" => fork }, "candidate")
    both = { "fork" => fork, "upstream" => upstream }
    assert_equal [["rubyspins/spinel", fork], ["matz/spinel", upstream]], Canary.sources(both, "candidate")
    assert_equal [["rubyspins/spinel", fork]], Canary.sources(both, "baseline")
  end

  def test_reject_bad_input
    assert_raises(RuntimeError) { Canary.prepare({ "fork" => "-x" }, "baseline") }
    assert_raises(RuntimeError) { Canary.verify(".", "0" * 40) }
  end
end

require_relative "check"
class CheckTest < Minitest::Test
  def test_dependencies
    jobs = Canary::GEMS.fetch("spin-jobs")
    assert_equal({ "spinoff" => "v0.9.0", "spin-road" => "v0.7.0" },
      Canary.dependencies(jobs, "  SPINOFF_REF: v0.9.0\n  ROAD_REF: v0.7.0"))
    assert_raises(RuntimeError) { Canary.dependencies(jobs, "") }
    assert_includes Canary::GEMS["spinoff"]["checks"], "bundle exec bin/probe --postgres"
    assert_raises(RuntimeError) { Canary.checkout("spin-road", "HEAD") }
  end
end

require_relative "jobs"
class JobsTest < Minitest::Test
  def test_combinations
    builds, checks = Canary.jobs({ "gems" => Canary::GEMS }, %w[baseline candidate])
    assert_equal 4, builds.uniq.size
    assert_equal 76, checks.uniq.size
    assert_equal ["3.4"], checks.select { |c| c["project"] == "spin-memo" }.map { |c| c["ruby"] }.uniq
  end
end

require_relative "replay"
class ReplayTest < Minitest::Test
  def test_replay
    assert_equal 7, Canary.replays.sum { |r| r["checks"].size }
    refute Canary.expected?("73b9ab8a38", "spinoff", [])
    failure = { "command" => "bundle exec bin/probe --postgres", "status" => "failure", "error" => "NoMethodError" }
    assert Canary.expected?("a7142888b3", "spinoff", [failure])
    refute Canary.expected?("73b9ab8a38", "spinoff", [failure])
  end
end

require_relative "report"
class ReportTest < Minitest::Test
  def rows
    sha = "a" * 40
    Canary::OS.to_h { |os| [[os, "spinel", "build"], ["pass", nil, sha]] }
      .merge([Canary::OS.first, "spin-jobs", "bin/verify"] => ["pass", nil, sha],
        [Canary::OS.first, "spin-campfire", "bin/build"] => ["pass", nil, sha])
  end
  SNAPSHOT = { "fork" => "a" * 40, "gems" => { "spin-jobs" => "c" * 40 } }

  def test_all_passed
    text, green = Canary.summary(SNAPSHOT, rows)
    assert green
    assert_includes text, "4 of 4 checks passed"
  end

  def test_a_failure_is_shown_without_secrets
    failed = rows.merge([Canary::OS.first, "spin-jobs", "a | b"] => ["failure", "oops password=hello", "a" * 40])
    text, green = Canary.summary(SNAPSHOT, failed)
    refute green
    assert_includes text, "| spin-jobs | a &#124; b | ubuntu-24.04 | failure | oops [redacted] |"
  end

  def test_an_app_does_not_decide
    _, green = Canary.summary(SNAPSHOT, rows.merge([Canary::OS.first, "spin-campfire", "bin/build"] => ["failure", "x", nil]))
    assert green
  end

  def test_missing_results_are_not_a_pass = refute Canary.summary(SNAPSHOT, Canary.collect(SNAPSHOT, "candidate", "missing")).last
end

class WorkflowTest < Minitest::Test
  def test_on_demand_and_read_only
    text = File.read(".github/workflows/compatibility.yml")
    workflow = YAML.safe_load(text)
    assert_equal ["workflow_dispatch"], workflow["on"].keys
    assert_equal({ "contents" => "read" }, workflow["permissions"])
    refute_match(/secrets\.|: write/, text + File.read(".github/workflows/test.yml"))
  end
end

class DiagnosticTest < Minitest::Test
  def test_reports_the_actual_contradiction
    lines = ["build failed\n"] + ["warning\n"] * 20 + ["--strict-rbs: parameter id of Job#initialize widened to untyped\n"]
    result = { "status" => "failure", "command" => "bin/verify", "error" => Canary.diagnostic(lines) }
    assert Canary.expected?("855c5f0196", "spin-jobs", [result])
    result["error"] = "--strict-rbs: parameter attempt of delay_ms"
    refute Canary.expected?("855c5f0196", "spin-jobs", [result])
  end
end

class PinFixtureTest < Minitest::Test
  def test_road_repin_includes_the_expected_diagnostic
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        FileUtils.mkdir_p(%w[lib/road probes/expected build/rbs])
        old = "a" * 40
        File.write("lib/road/version.rb", "  SPINEL = \"#{old}\"\n")
        fixture = "probes/expected/rack_middleware_warning.txt"
        File.write(fixture, "a warning (not the pinned #{old[0, 12]})\n#{old}\n")
        File.write("DEVELOPING.md", "#{old} /spinel/tree/#{old[0, 10]}")
        paths = Canary.repin("spin-road", dir, "b" * 40)
        assert_equal ["lib/road/version.rb", fixture, "DEVELOPING.md"], paths
        assert_equal "a warning (not the pinned bbbbbbbbbbbb)\n#{old}\n", File.read(fixture)
        assert_includes File.read("DEVELOPING.md"), "/spinel/tree/bbbbbbbbbb"
        File.write("build/rbs/road-road.build.log", "Hash, which no conversion keeps\n")
        assert_match(/Hash/, Canary.road_errors("bin/probe --rbs").join)
        assert_empty Canary.road_errors("bin/probe")
      end
    end
  end
end

class CrubyFailureTest < Minitest::Test
  def test_campfire_timing_failure
    lines = ["spec/a_spec.rb: 23 examples, 0 failures\n"] * 12
    lines += ["== spec/unfurl_spec.rb\n", "Failures:\n", "  1) Link previews\n", "expected 7.12 to be < 7\n"]
    message = Canary.diagnostic(lines)
    assert_includes message, "spec/unfurl_spec.rb"
    assert_includes message, "expected 7.12"
    refute_includes message, "0 failures"
  end
end
