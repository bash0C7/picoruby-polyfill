require "digest"

module Digest
  class SHA256 < Base
    def digest_length
      32
    end

    def block_length
      64
    end

    private

    def algorithm
      :sha256
    end
  end

  class SHA384 < Base
    def digest_length
      48
    end

    def block_length
      128
    end

    private

    def algorithm
      :sha384
    end
  end

  class SHA512 < Base
    def digest_length
      64
    end

    def block_length
      128
    end

    private

    def algorithm
      :sha512
    end
  end
end
