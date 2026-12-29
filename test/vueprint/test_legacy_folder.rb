# frozen_string_literal: true

require 'test_helper'

# Vueprint was called Sakusei until 0.7, so .sakusei folders must keep working.
class TestLegacyFolder < Minitest::Test
  def with_packs(*folders)
    Dir.mktmpdir do |root|
      folders.each do |folder, pack|
        path = File.join(root, folder, 'style_packs', pack)
        FileUtils.mkdir_p(path)
        File.write(File.join(path, 'style.css'), "/* #{folder} */")
      end
      yield root
    end
  end

  def test_a_pack_in_the_old_folder_is_found
    with_packs(['.sakusei', 'house']) do |root|
      assert_equal 'house', Vueprint::StylePack.discover(root, 'house').name
      assert_equal 'house', Vueprint::StylePack.discover(root).name
    end
  end

  def test_the_new_folder_wins_when_both_have_the_pack
    with_packs(['.sakusei', 'house'], ['.vueprint', 'house']) do |root|
      assert_includes Vueprint::StylePack.discover(root, 'house').path, '.vueprint'
    end
  end

  def test_packs_in_both_folders_are_listed
    with_packs(['.sakusei', 'old'], ['.vueprint', 'new']) do |root|
      names = Vueprint::StylePack.list_available(root).map { |pack| pack[:name] }
      assert_includes names, 'old'
      assert_includes names, 'new'
    end
  end

  def test_the_default_set_in_the_old_folder_is_kept
    with_packs(['.sakusei', 'a'], ['.sakusei', 'b']) do |root|
      File.write(File.join(root, '.sakusei', 'config.yml'), "default_style: b\n")
      assert_equal 'b', Vueprint::StylePack.discover(root).name
    end
  end
end
