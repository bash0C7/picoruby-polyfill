module Nokogiri
  def self.uses_gumbo?
    false
  end

  module XML
    class Node
    end

    class Document < Node
    end

    class DocumentFragment < Node
    end
  end

  module HTML4
    class Document < XML::Document
    end

    class DocumentFragment < XML::DocumentFragment
    end
  end
end
