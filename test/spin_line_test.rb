require "spin_line"

puts "version=#{SpinLine::VERSION}"
puts "init_count=#{SpinLine.init_count}"
puts "ascii=#{SpinLine.label("ruby")}"
puts "trimmed=#{SpinLine.label("  spinel  ")}"
puts "unicode=#{SpinLine.label("ルビー ruby")}"
puts "tags=#{SpinLine.join_tags(["ruby", "", "  ", "ルビー", nil, "native"])}"
puts "empty_tags=#{SpinLine.join_tags([])}"

begin
  SpinLine.label("   ")
  puts "blank_error=missed"
rescue ArgumentError => e
  puts "blank_error=#{e.message}"
end

begin
  SpinLine.label(nil)
  puts "nil_error=missed"
rescue ArgumentError => e
  puts "nil_error=#{e.message}"
end
