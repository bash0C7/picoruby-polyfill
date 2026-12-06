require "digest"

module Digest
  class MD5 < Base
    def digest_length
      16
    end

    def block_length
      64
    end

    private

    def algorithm
      :md5
    end
  end
end
