# Reads each leg's log (logs/FIX--LEG/gate.log) and answers for each fix:
# every slice ran, every leg is green, and the plan reports of all the legs
# together pass tools/plan_check.awk.
require "open3"

root = ARGV.fetch(0)
workflow = File.read(File.join(__dir__, ".github/workflows/gate.yml"))
legs = workflow[/^        leg: \[(.*)\]/, 1].split(", ")
shards = workflow[/TEST_SHARDS: (\d+)/, 1].to_i
fixes = workflow[/^        fix:\n((?: +- .*\n)+)/, 1].scan(/- (\S+)@/).flatten
abort "the slices and the legs differ" unless legs.grep(/^test-/).size == shards &&
                                              legs.grep(/^spec-/).size == workflow[/SPEC_SHARDS: (\d+)/, 1].to_i

def strict(script, name) = script[/^#{name}="([^"]*)"/, 1] || abort("no #{name} in plan_check.sh")

ok = fixes.map do |fix|
  problems = []
  logs = legs.to_h do |leg|
    path = File.join(root, "#{fix}--#{leg}", "gate.log")
    [leg, File.exist?(path) ? File.binread(path).force_encoding("UTF-8").scrub : ""]
  end
  logs.each { |leg, log| problems << "#{leg}: #{log.empty? ? 'no log' : 'red'}" unless log.include?("leg #{leg}: GREEN") }

  counts = logs.filter_map { |leg, log| log[/^coverage: tests \S+ (\d+) of (\d+)/] && [$1.to_i, $2.to_i] }
  listed = counts.sum(&:first)
  whole = counts.map(&:last).uniq
  problems << "the slices list #{listed} tests of #{whole.join(' or ')}" unless whole == [listed]
  ran = logs.reject { |leg, _| leg.start_with?("promote-") }.values.join.scan(/^Tests: (\d+) pass, (\d+) fail, (\d+) error/).map { |row| row.map(&:to_i) }.transpose.map(&:sum)
  promote = logs.select { |leg, _| leg.start_with?("promote-") }.values.join.scan(/^Tests: (\d+) pass, (\d+) fail, (\d+) error/).map { |row| row.map(&:to_i) }.transpose.map(&:sum)
  spec = logs.values.join.scan(/^rubyspec-gate\[\S+\]: all (\d+) expected/).flatten.sum(&:to_i)

  dir = File.join(root, "#{fix}--rest")
  if File.exist?(File.join(dir, "plan_check.sh"))
    script = File.read(File.join(dir, "plan_check.sh"))
    env = %w[STRICT_PROGRAMS STRICT_UCALL_PROGRAMS].to_h { |name| [name, strict(script, name)] }
    out, status = Open3.capture2e(env, "awk", "-f", File.join(dir, "plan_check.awk"), *Dir[File.join(root, "#{fix}--*", "plan.txt")])
    problems << "plan-check: red\n#{out}" unless status.success?
  else
    problems << "plan-check: no script from the rest leg"
  end

  puts "## #{fix}: #{problems.empty? ? 'ALL GREEN' : 'RED'}", ""
  puts "Tests: #{ran.join(' / ')} pass / fail / error, of #{listed} listed; ruby/spec: #{spec} examples pass", "Tests under promote: #{promote.join(' / ')} pass / fail / error", ""
  problems.each { |problem| puts "- #{problem}" }
  failing = logs.flat_map do |leg, log|
    log.lines.grep(/^FAIL|^ERR|: FAIL\b|regression\(s\)|\tFAIL\t|\*\*\*.*Error|coverage lost|gate-legs has changed/).map { |line| "#{leg}: #{line.strip}" }
  end
  puts "", "```", failing.uniq, "```" unless failing.empty?
  puts
  problems.empty?
end
exit ok.all?
