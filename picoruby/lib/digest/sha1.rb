require "digest"

module Digest
  class SHA1 < Base
    def digest_length
      20
    end

    def block_length
      64
    end

    private

    def algorithm
      :sha1
    end
  end
end
