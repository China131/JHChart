Pod::Spec.new do |s|
  s.name             = 'JHChart'
  s.version          = '2.5.0'
  s.summary          = 'Customizable iOS charts drawn with UIKit and Core Animation.'
  s.homepage         = 'https://github.com/China131/JHChart'
  s.license          = { :type => 'MIT', :file => 'LICENSE' }
  s.author           = { 'China131' => '13162255392@163.com' }
  s.platform         = :ios, '8.0'
  s.source           = { :git => 'https://github.com/China131/JHChart.git', :tag => "v#{s.version}" }
  s.source_files     = 'JHChartDemo/JHChart/*.{h,m}'
  s.private_header_files = 'JHChartDemo/JHChart/{JHMarkerPixels,JHPathSampling,JHFinancialIndicatorsInternal,JHChartAccessibilityInternal,JHChartRenderingInternal,JHChartOverlayInternal,JHPlotInternal,JHStatisticsInternal}.h'
  s.frameworks       = 'UIKit', 'QuartzCore'
  s.weak_frameworks  = 'Accessibility'
  s.requires_arc     = true
end
