require "yaml"

module Canary
  SHA = /\A[0-9a-f]{40}\z/
  PINS = {
    "ci" => [".github/workflows/ci.yml", /^  SPINEL_REV: +\K\h{40}\b/],
    "road" => ["lib/road/version.rb", /^  SPINEL = "\K\h{40}(?=")/],
    "env" => ["deps.env", /^SPINEL_REV=\K\h{40}\b/]
  }
  def self.validate(matrix)
    matrix.each do |name, row|
      raise "bad repository" unless name.match?(/\A(?:spin-[a-z-]+|spinoff)\z/)
      raise "missing checks" unless row.fetch("checks").any?
      PINS.fetch(row["pin"]) if row["pin"]
      row.fetch("dependencies", []).each { |dep| matrix.fetch(dep) }
    end
    matrix
  end
  GEMS = validate(YAML.safe_load_file(File.join(__dir__, "matrix.yml"), aliases: true))

  def self.repin(repo, dir, sha)
    raise "invalid SHA" unless SHA.match?(sha)
    kind = GEMS.fetch(repo)["pin"]
    return unless kind
    path, pattern = PINS.fetch(kind)
    file = File.join(dir, path)
    source = File.read(file)
    raise "expected one pin in #{path}" unless source.scan(pattern).one?
    old = source[pattern]
    File.write(file, source.sub(pattern, sha))
    paths = [path]
    # Road checks the literal compiler revision in CLI output. Change only
    # that field, leaving every other character of the expected output alone.
    update = lambda do |relative, &block|
      full = File.join(dir, relative)
      next unless File.file?(full)
      before = File.read(full)
      after = block.call(before)
      next if before == after
      File.write(full, after)
      paths << relative
    end
    case repo
    when "spin-road"
      update.call("probes/expected/rack_middleware_warning.txt") do |text|
        text.gsub("not the pinned #{old[0,12]})", "not the pinned #{sha[0,12]})")
      end
      update.call("DEVELOPING.md") do |text|
        text.gsub(old,sha).gsub("/spinel/tree/#{old[0,10]}", "/spinel/tree/#{sha[0,10]}")
      end
    when "spinoff"
      update.call("docs/contract.md") do |text|
        text.gsub(/^Spinoff CI uses Spinel `\h{10,40}`/, "Spinoff CI uses Spinel `#{sha[0,10]}`")
      end
      update.call("DEVELOPING.md") do |text|
        text.gsub("Spinoff’s CI revision", "the previously tested Spinel revision")
      end
    end
    paths
  end
end
