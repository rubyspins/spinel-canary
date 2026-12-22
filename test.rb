require "open3"
require "minitest/autorun"
require "tmpdir"
require "fileutils"
require_relative "matrix"

class MatrixTest < Minitest::Test
  def test_inventory
    assert_equal 15, Canary::GEMS.size
    assert_equal 11, Canary::GEMS.values.count { |row| row["pin"] }
    assert_raises(KeyError) { Canary.validate("spin-bad" => {"checks"=>["test"], "pin"=>"oops"}) }
    assert_nil Canary.repin("spin-react", ".", "a"*40)
  end

  def test_unique_pin
    {"spin-road"=>'  SPINEL = "SHA"', "spin-jobs"=>"  SPINEL_REV: SHA # old", "spin-campfire"=>"SPINEL_REV=SHA"}.each do |repo, line|
      Dir.mktmpdir do |dir|
        path = File.join(dir, Canary::PINS.fetch(Canary::GEMS[repo]["pin"]).first)
        FileUtils.mkdir_p(File.dirname(path))
        File.write(path, line.sub("SHA", "a"*40))
        Canary.repin(repo, dir, "b"*40)
        assert_equal line.sub("SHA", "b"*40), File.read(path)
        File.write(path, (File.read(path)+"\n")*2)
        assert_raises(RuntimeError) { Canary.repin(repo, dir, "c"*40) }
      end
    end
  end
end

require_relative "revisions"
class RevisionTest < Minitest::Test
  def test_skip
    s = {"fork"=>"a", "upstream"=>"b", "gems"=>{"spin-jobs"=>"one"}}
    state = Canary.pending(s, {}).to_h { |l| [l, {"key"=>Canary.key(s,l), "complete"=>true}] }
    assert_empty Canary.pending(s, state)
    assert_equal ["candidate"], Canary.pending(s.merge("upstream"=>"c"), state)
    assert_equal 2, Canary.pending(s.merge("config"=>"next"), state).size
    assert_equal 2, Canary.pending(s.merge("gems"=>{}), state).size
    state["baseline"]["complete"] = false
    assert_equal ["baseline"], Canary.pending(s, state)
  end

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
        base = commit.call("a","base")
        fork = commit.call("a","fork")
        git.call("checkout","-q",base)
        good = commit.call("b","other")
        merged = Canary.merge(fork, good)
        assert_equal merged, Canary.merge(fork, good)
        assert_equal fork, Canary.merge(fork, base)
        assert_equal "#{fork} #{good}", git.call("show","-s","--format=%P",merged)
        bad = commit.call("a","different")
        assert_raises(Canary::Conflict) { Canary.merge(fork, bad) }
        assert_equal bad, git.call("rev-parse","HEAD")
      end
    end
  end
end

require_relative "build"
class BuildTest < Minitest::Test
  def test_reject_bad_input
    assert_raises(RuntimeError) { Canary.prepare({"fork"=>"-x"}, "baseline") }
    assert_raises(RuntimeError) { Canary.verify(".", "0"*40) }
  end
end

require_relative "check"
class CheckTest < Minitest::Test
  def test_dependencies
    jobs = Canary::GEMS.fetch("spin-jobs")
    assert_equal({"spinoff"=>"v0.9.0","spin-road"=>"v0.7.0"},
      Canary.dependencies(jobs,"  SPINOFF_REF: v0.9.0\n  ROAD_REF: v0.7.0"))
    assert_raises(RuntimeError) { Canary.dependencies(jobs, "") }
    assert_includes Canary::GEMS["spinoff"]["checks"], "bundle exec bin/probe --postgres"
    assert_raises(RuntimeError) { Canary.checkout("spin-road","HEAD") }
  end
end

require_relative "jobs"
class JobsTest < Minitest::Test
  def test_combinations
    builds, checks = Canary.jobs({"gems"=>Canary::GEMS}, %w[baseline candidate])
    assert_equal 4, builds.uniq.size
    assert_equal 60, checks.uniq.size
    assert_equal ["3.4"], checks.select { |c| c["project"] == "spin-memo" }.map { |c| c["ruby"] }.uniq
  end
end

require_relative "replay"
class ReplayTest < Minitest::Test
  def test_replay
    assert_equal 7, Canary.replays.sum { |r| r["checks"].size }
    refute Canary.expected?("73b9ab8a38","spinoff",[])
    failure = {"command"=>"bundle exec bin/probe --postgres","status"=>"failure","error"=>"NoMethodError"}
    assert Canary.expected?("a7142888b3", "spinoff", [failure])
    refute Canary.expected?("73b9ab8a38", "spinoff", [failure])
  end
end

require_relative "report"
class ReportTest < Minitest::Test
  def test_recovery
    state = {}
    snap = {"fork"=>"a"*40,"upstream"=>"b"*40,"gems"=>{"spin-jobs"=>"c"*40}}
    rows = Canary.collect(snap, "baseline", "missing")
    refute Canary.reduce(state, snap,"baseline",rows)["complete"]
    rows.each_value { |r| r.replace(["pass",nil,snap["fork"]]) }
    key = ["ubuntu-24.04","spin-jobs","bin/verify"]
    rows[key] = ["pass",nil,snap["fork"]]
    Canary.reduce(state,snap,"baseline",rows)
    calls = []
    api = ->(*args) { calls << args; 17 }
    rows[key] = ["failure","oops at 23 password=hello",snap["fork"]]
    2.times do
      Canary.reduce(state,snap,"candidate",rows)
      Canary.issues(state,"url",api)
    end
    assert_equal 1, calls.size
    assert_match(/Compiler regression/, calls.first[1])
    refute_includes calls.first[2], "hello"
    rows[key][1] = "oops at 55"
    Canary.reduce(state,snap,"candidate",rows)
    Canary.issues(state,"url",api)
    rows[key][0] = "pass"
    Canary.reduce(state,snap,"candidate",rows)
    Canary.issues(state,"url",api)
    assert_equal "closed", calls.last.last
  end
end

require_relative "promote"
class PromotionTest < Minitest::Test
  def test_guardrails
    s = {"fork"=>"a","upstream"=>"b"}
    t = 200_000
    state = {"successful"=>["a","b"],"validated"=>true,"started"=>0}
    %w[baseline candidate].each do |l|
      state[l] = {"complete"=>true,"green"=>true,"key"=>Canary.key(s,l),"sha"=>l=="baseline" ? "a" : "c"}
    end
    assert_empty Canary.proposals(state,s,100)
    assert_empty Canary.proposals(state.merge("successful"=>["a","a"]),s,t)
    assert_empty Canary.proposals(state.merge("validated"=>false),s,t)
    assert_empty Canary.proposals(state,s.merge("fork"=>"new"),t)
    assert_equal 12, Canary.proposals(state,s,t).size
    state["repinned"] = t
    assert_equal ["spinel"], Canary.proposals(state,s,t)
    state["candidate"]["green"] = false
    assert_empty Canary.proposals(state,s,t)
    assert_equal 11, Canary.proposals(state,s,t,force:true).size
  end
end

require_relative "run"
class WorkflowTest < Minitest::Test
  def test_workflow
    workflow = YAML.safe_load_file(".github/workflows/hourly.yml")
    assert_equal [{"cron"=>"17 */2 * * *"}], workflow.dig("on","schedule")
    watch = YAML.safe_load_file(".github/workflows/watch.yml")
    assert_equal [workflow.fetch("name")], watch.dig("on","workflow_run","workflows")
    assert_equal [{"cron"=>"47 * * * *"}], watch.dig("on","schedule")
    assert_equal "read", workflow.dig("permissions","contents")
    refute_includes File.read(".github/workflows/test.yml"), "secrets."
    refute_includes File.read(".github/workflows/test.yml"), "contents: write"
  end
end

class DiagnosticTest < Minitest::Test
  def test_reports_the_actual_contradiction
    lines = ["build failed\n"] + ["warning\n"]*20 + ["--strict-rbs: parameter id of Job#initialize widened to untyped\n"]
    result = {"status"=>"failure","command"=>"bin/verify","error"=>Canary.diagnostic(lines)}
    assert Canary.expected?("855c5f0196","spin-jobs",[result])
    result["error"] = "--strict-rbs: parameter attempt of delay_ms"
    refute Canary.expected?("855c5f0196","spin-jobs",[result])
  end
end

class PreviewTest < Minitest::Test
  def test_read_only
    config = YAML.safe_load_file(".github/workflows/preview.yml")
    assert_equal({"contents"=>"read"}, config.fetch("permissions"))
    assert_equal "true", config.dig("jobs","summary","steps").last.dig("env","MANUAL")
  end
end

class RollingTest < Minitest::Test
  def test_existing_pr_is_refreshed
    calls = []
    api = Canary.dup
    api.define_singleton_method(:capture) do |*args|
      calls << args
      "27"
    end
    api.save_pr("rubyspins/spinel","master","canary/upstream","Sync","url")
    assert_equal %w[gh pr edit 27], calls.last.first(4)
    assert_includes calls.first, "canary/upstream"
  end

  def test_no_repeat_on_unchanged_snapshot
    s = {"fork"=>"a","upstream"=>"b"}
    state = {"started"=>0,"validated"=>true,"successful"=>["x","y"],"repinned"=>200_000,"proposed"=>"c"}
    %w[baseline candidate].each do |lane|
      state[lane] = {"key"=>Canary.key(s,lane),"complete"=>true,"green"=>true,"sha"=>lane=="baseline" ? "a" : "c"}
    end
    assert_empty Canary.proposals(state,s,200_100)
  end
end

class PinFixtureTest < Minitest::Test
  def test_road_repin_includes_the_expected_diagnostic
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        FileUtils.mkdir_p(%w[lib/road probes/expected build/rbs])
        old = "a"*40
        File.write("lib/road/version.rb", "  SPINEL = \"#{old}\"\n")
        fixture = "probes/expected/rack_middleware_warning.txt"
        File.write(fixture, "a warning (not the pinned #{old[0,12]})\n#{old}\n")
        File.write("DEVELOPING.md", "#{old} /spinel/tree/#{old[0,10]}")
        paths = Canary.repin("spin-road",dir,"b"*40)
        assert_equal ["lib/road/version.rb",fixture,"DEVELOPING.md"], paths
        assert_equal "a warning (not the pinned bbbbbbbbbbbb)\n#{old}\n", File.read(fixture)
        assert_includes File.read("DEVELOPING.md"), "/spinel/tree/bbbbbbbbbb"
        File.write("build/rbs/road-road.build.log","Hash, which no conversion keeps\n")
        assert_match(/Hash/, Canary.road_errors("bin/probe --rbs").join)
        assert_empty Canary.road_errors("bin/probe")
      end
    end
  end

  def test_contract_preserves_dated_results
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        FileUtils.mkdir_p(%w[.github/workflows docs])
        File.write(".github/workflows/ci.yml", "  SPINEL_REV: #{"a"*40}\n")
        File.write("docs/contract.md","Spinoff CI uses Spinel `cccccccccc` for these checks.\nChecked on cccccccccc.")
        Canary.repin("spinoff",dir,"b"*40)
        assert_equal "Spinoff CI uses Spinel `bbbbbbbbbb` for these checks.\nChecked on cccccccccc.",File.read("docs/contract.md")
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
    snapshot = {"fork"=>"a"*40, "upstream"=>"b"*40, "gems"=>{"spin-campfire"=>"c"*40}}
    state = {}
    rows = Canary::OS.to_h { |os| [[os,"spinel","build"], ["pass",nil,snapshot["fork"]]] }
    key = [Canary::OS.first, "spin-campfire", "bin/test cruby"]
    rows[key] = ["pass",nil,snapshot["fork"]]
    Canary.reduce(state,snapshot,"baseline",rows)
    rows[key] = ["failure",message,"d"*40]
    result = Canary.reduce(state,snapshot,"candidate",rows)
    refute result["green"]
    assert_equal "Downstream failure", result["failures"].fetch(key.join("|"))["kind"]
  end
end

class ScheduleTest < Minitest::Test
  def watch(runs, actor: "", previous: "")
    workflow = YAML.safe_load_file(".github/workflows/watch.yml")
    script = workflow.dig("jobs","check","steps",0,"run")
    stub = <<~'SH'
      gh() {
        case "$1 $2" in
          "issue list") echo "$PREVIOUS" ;;
          "api "*branch=main*event=$EVENT\&status=completed*) echo "$RUNS" ;;
          "issue create") echo alert ;;
          "issue close") echo "close $3" ;;
          *) exit 2 ;;
        esac
      }
      date() {
        if [[ $1 == +%s ]]; then echo 20000; else echo "$2"; fi
      }
    SH
    env = {"TIMER_ACTOR"=>actor, "PREVIOUS"=>previous, "GH_REPO"=>"example/repo",
           "EVENT"=>actor.empty? ? "schedule" : "workflow_dispatch",
           "RUNS"=>JSON.generate(workflow_runs:runs)}
    output, status = Open3.capture2(env, "bash", "-eo", "pipefail", "-c", stub + script)
    [status.exitstatus, output.strip]
  end

  def test_five_hour_boundary
    assert_equal [0, ""], watch([{conclusion:"success", updated_at:"2001"}])
    assert_equal [1, "alert"], watch([{conclusion:"success", updated_at:"2000"}])
    assert_equal [1, "alert"], watch([])
  end

  def test_only_matching_timer_can_clear_an_external_alert
    run = {actor:{login:"timer"}, display_title:"External compatibility timer",
           conclusion:"failure", updated_at:"2001"}
    unrelated = [run.merge(actor:{login:"someone"}), run.merge(display_title:"Spinel compatibility"),
                 run.merge(conclusion:"cancelled")]
    assert_equal [1, ""], watch(unrelated, actor:"timer", previous:"3")
    assert_equal [0, "close 3"], watch(unrelated + [run], actor:"timer", previous:"3")
  end
end
