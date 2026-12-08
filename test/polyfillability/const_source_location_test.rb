require_relative "check"

class ConstSourceLocationProbe
  DEFINED = 1
end

check("Module#const_source_location of a defined constant", true) { ConstSourceLocationProbe.const_source_location(:DEFINED).is_a?(Array) }
check("Module#const_source_location of an undefined constant", nil) { ConstSourceLocationProbe.const_source_location(:UNDEFINED) }
check("Module#const_source_location with inherit", [true, nil]) do
  [ConstSourceLocationProbe.const_source_location(:String).is_a?(Array), ConstSourceLocationProbe.const_source_location(:String, false)]
end

check_finish
