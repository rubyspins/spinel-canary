require_relative "build"

module Canary
  DEPS = { "spinoff" => "SPINOFF", "spin-road" => "ROAD" }

  def self.checkout(repo, sha)
    raise "bad ref" unless SHA.match?(sha)

    capture("git", "init", "-q", repo)
    capture("git", "-C", repo, "fetch", "-q", "--depth=1", "https://github.com/rubyspins/#{repo}.git", sha)
    capture("git", "-C", repo, "checkout", "-q", "--detach", sha)
  end

  def self.dependencies(row, ci)
    row.fetch("dependencies", []).to_h do |dep|
      prefix = DEPS.fetch(dep)
      tag = ci[/^  #{prefix}_REF: +(v[\d.]+)\b/, 1] or raise "missing #{prefix}_REF"
      [dep, tag]
    end
  end

  def self.diagnostic(lines)
    if (index = lines.index { |line| line.strip == "Failures:" })
      spec = lines.take(index).reverse.find { |line| line.start_with?("== spec/") }
      return ([spec] + lines[index, 8]).compact.join[0, 1600]
    end
    lines = lines.reject { |line| line.match?(/\b0 failures?\b/i) }
    errors = lines.grep(/error:|--strict-rbs:|NoMethodError|no conversion|nothing written|refused/i)
    errors = lines.grep(/fail|widened/i) if errors.empty?
    (errors.empty? ? lines.last(8) : errors.first(8)).join[0, 1600]
  end

  def self.road_errors(cmd)
    directory = cmd.end_with?("--rbs") ? "build/rbs" : "build"
    Dir.glob("#{directory}/*.build.log").each do |file|
      next if File.symlink?(file)

      errors = File.foreach(file).grep(/no conversion|error:|--strict-rbs:/i)
      return errors.first(8) unless errors.empty?
    end
    []
  end

  def self.exercise(repo, snapshot, sha)
    row = GEMS.fetch(repo)
    results = []
    log = File.expand_path("checks.log")
    FileUtils.touch(log)
    begin
      root = File.expand_path("spinel")
      verify(root, sha)
      ENV.update("SPINEL_ROOT" => root, "PATH" => "#{root}/bin:#{ENV.fetch("PATH")}",
        "SPINEL_REV" => sha, "SPINEL_REVISION" => sha)
      checkout(repo, snapshot.fetch("gems").fetch(repo))
      repin(repo, repo, sha)
      dependencies(row, File.read("#{repo}/.github/workflows/ci.yml")).each do |dep, tag|
        path = File.expand_path(dep)
        capture("git", "clone", "-q", "--depth=1", "--branch", tag, "https://github.com/rubyspins/#{dep}.git", path)
        ENV["#{DEPS.fetch(dep)}_SRC"] = path
        ENV["#{DEPS.fetch(dep)}_LIB"] = "#{path}/lib"
      end
      Dir.chdir(repo) do
        %w[setup checks].each do |stage|
          row.fetch(stage, []).each do |cmd|
            next if ENV["IN_CANARY"] && cmd.start_with?("S3_SERVER=garage ")

            puts "Running #{cmd}"
            offset = File.size(log)
            ok = system("bash", "-euo", "pipefail", "-c", cmd, out: [log, "a"], err: %i[child out])
            status = if ok
                       "pass"
                     else
                       (stage == "setup" ? "infrastructure" : "failure")
                     end
            excerpt = ""
            unless ok
              lines = File.read(log, nil, offset).scrub.lines
              if repo == "spin-road"
                details = road_errors(cmd)
                File.open(log, "a") { |io| io.puts details }
                lines = details + lines
              end
              excerpt = diagnostic(lines)
              warn excerpt
            end
            results << { "status" => status, "command" => cmd, "error" => excerpt }
            return if status == "infrastructure"
          end
        end
      end
    rescue StandardError => e
      results << { "status" => "infrastructure", "command" => "setup", "error" => e.message }
    ensure
      File.write("checks.json", JSON.generate(results))
    end
  end
end

if $PROGRAM_NAME == __FILE__
  build = JSON.parse(File.read("build.json"))
  Canary.exercise(ENV.fetch("PROJECT"), JSON.parse(ENV.fetch("SNAPSHOT")), build.fetch("sha")) if build["status"] == "pass"
end
