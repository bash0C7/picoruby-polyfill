require_relative "check"

class Ruby2KeywordsForwarder
  ruby2_keywords def forward(*args)
    args
  end
end

check("Module#ruby2_keywords returns nil and keeps the method", [nil, [1, 2]]) do
  result = Class.new { def run(*args); args; end }.class_eval { ruby2_keywords :run }
  [result, Ruby2KeywordsForwarder.new.forward(1, 2)]
end
check("Module#ruby2_keywords is private", [true, false]) do
  [Module.private_method_defined?(:ruby2_keywords), Module.public_method_defined?(:ruby2_keywords)]
end
check("Proc#ruby2_keywords returns the proc", [true, [1, 2]]) do
  pr = proc { |*args| args }
  [pr.ruby2_keywords.equal?(pr), pr.call(1, 2)]
end

check_finish
