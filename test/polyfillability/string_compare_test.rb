require_relative "check"

check("String#== of ASCII bytes in UTF-8 and BINARY", true) { "a" == "a".b }
check("String#eql? of ASCII bytes in UTF-8 and BINARY", true) { "a".eql?("a".b) }
check("String#hash of ASCII bytes in UTF-8 and BINARY", true) { "a".hash == "a".b.hash }
check("String#<=> of ASCII bytes in UTF-8 and BINARY", 0) { "a" <=> "a".b }
check_finish
