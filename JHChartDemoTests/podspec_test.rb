require 'minitest/autorun'
require 'cocoapods-core'

class JHChartPodspecTest < Minitest::Test
  # 通过 CocoaPods 的解析器读取规格，检查本地集成使用的源码和许可证。
  def test_local_pod_contains_the_library_sources
    root = File.expand_path('..', __dir__)
    spec = Pod::Specification.from_file(File.join(root, 'JHChart.podspec'))
    patterns = spec.consumer(:ios).source_files
    sources = Dir.chdir(root) { Dir.glob(patterns).sort }
    expected = Dir.chdir(root) { Dir.glob('JHChartDemo/JHChart/*.{h,m}').sort }
    refute_empty expected
    assert_equal expected, sources
    assert File.file?(File.join(root, spec.license.fetch(:file)))
  end
end
