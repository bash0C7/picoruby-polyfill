class Module
  private def ruby2_keywords(name, *names)
    nil
  end
end

class Proc
  def ruby2_keywords
    self
  end
end
