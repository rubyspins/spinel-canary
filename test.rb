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
