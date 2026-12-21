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
    File.write(file, source.sub(pattern, sha))
    path
  end
end
