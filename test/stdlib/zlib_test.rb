require_relative "check"
require "zlib"
require "stringio"

def hex(s)
  s.unpack("H*")[0]
end

def unhex(s)
  [s].pack("H*")
end

WORDS = %w[the quick brown fox jumps over lazy dog alpha beta gamma delta epsilon zeta eta theta iota kappa lambda mu nu xi omicron pi rho sigma tau upsilon phi chi psi omega rails picoruby gzip stream block]

def words_text(count, seed)
  x = seed
  parts = []
  count.times do
    x = (x * 1103515245 + 12345) & 0x7fffffff
    parts << WORDS[(x >> 8) % WORDS.size]
  end
  parts.join(" ")
end

TEXT1 = words_text(500, 1)
TEXT2 = words_text(300, 2)
LONG = words_text(150, 3) + "q" * 30000 + words_text(150, 3)
MAIN = "l1\nl2\r\nl3\n\nl4\nあい"
HELLO = "789ccb48cdc9c95728cf2fca4901001a0b045d"

Z_DYN6 = "789c6d56d962db300cfb15fd9ae27a89575ff3b1a5fefa110029c9eb1eea58164502e0a18ef9fa4aebd02ddbf9f84a1fcb333db6e5cf9cfa23d7cf0fac46582ed3d06dcb9c3ef3ba667f0e8bedc2627b2de9d739749f693fb63e4fe95cf761346bfbf18d75e0c2f7e7d3a3fd3ca7754fdd6b48d3997a3f15a7f7e13965373cffd94348eddf008307612dbffb2de5717de5f4cc13dc8c8bc1b0c008465e8ee5790d2b01e1db75f366a0c534d88f797a7cb8733ede433a5e7d5acda7efd912e1a7fe1931c5518ef4cea33f96b76216b1222c11891cb59702226332051810710e6d38052241ba8052462ffc11a4ff5029e5e7c8a79f6748ea401ca0c74ff8f2903c9459b27ef4e31139e2210b65182188dbc9c2a398b35a6af4d6974d46314171f6be030ac42a84204e09013ad493a50ccc098ee0270fe3ceb07d812979259cec5199a1aaa18e3a2cbfa185348437e5114849baed8a828e3b6d4e10e6fa6fc6afe01b28184e945c4d396a1b2bdedf51a55355a326e85bd059fe1841350519bd4a602dcd980ded3bd9d2ca66e30ae3e4ea74dd6a57a363b7665f2e434f799598e648381bc6eefc56b1fe4d449547a34b90b5e0b9940fc5402e8400e3e58859c0d6a30f01237ed7993ef0c282e3c36b85d45c4c757948aadc400c7a2a83a4af192a85d8ce17819cebe403c57827107c1052224188c2276aa58147d9b4f44ebd29c0866baa04e6ea540784d26e663b73d28c201c579a99780b68d8655f8ad013e569d339d1ee4254268edb7226a3a023a584d9abc7fcb92585964517455cf3afd46b2da395109b815e277bd1970a1499f82516026e94bc51b8d4fba3bed6d9d6cc353ba40216f2b77749b04409aa1835bbdb09e2b25321f450b5e5c8af174338831132823f13b7194975720824317885a8a2480907fdb6c512018b540d263f88ed28bac1f15ff5c211541d134c04d5d7e6de8d22ec5c7e9a36bd70fb8722ca8954aed2ebc02dbb6f17f774b6375bcd8beae2aa9774bd5701b369366fd97cb612f850ad576f1777005461f1585b3019af2a899e57748196cdd48c44ce67356ae7987d27a412a839fbf636401188112a111e42c9e67616a73aaa79f2bccd65e19e4b8f36f30e18fe025a54babc"
Z_DYN9 = "78da6d56d962db300cfb15fd9ae27a89575ff3b1a5fefa110029c9eb1eea58164502e0a18ef9fa4aebd02ddbf9f84a1fcb333db6e5cf9cfa23d7cf0fac46582ed3d06dcb9c3ef3ba667f0e8bedc2627b2de9d739749f693fb63e4fe95cf761346bfbf18d75e0c2f7e7d3a3fd3ca7754fdd6b48d3997a3f15a7f7e13965373cffd94348eddf008307612dbffb2de5717de5f4cc13dc8c8bc1b0c008465e8ee5790d2b01e1db75f366a0c534d88f797a7cb8733ede433a5e7d5acda7efd912e1a7fe1931c5518ef4cea33f96b76216b1222c11891cb59702226332051810710e6d38052241ba8052462ffc11a4ff5029e5e7c8a79f6748ea401ca0c74ff8f2903c9459b27ef4e31139e2210b65182188dbc9c2a398b35a6af4d6974d46314171f6be030ac42a84204e09013ad493a50ccc098ee0270fe3ceb07d812979259cec5199a1aaa18e3a2cbfa185348437e5114849baed8a828e3b6d4e10e6fa6fc6afe01b28184e945c4d396a1b2bdedf51a55355a326e85bd059fe1841350519bd4a602dcd980ded3bd9d2ca66e30ae3e4ea74dd6a57a363b7665f2e434f799598e648381bc6eefc56b1fe4d449547a34b90b5e0b9940fc5402e8400e3e58859c0d6a30f01237ed7993ef0c282e3c36b85d45c4c757948aadc400c7a2a83a4af192a85d8ce17819cebe403c57827107c1052224188c2276aa58147d9b4f44ebd29c0866baa04e6ea540784d26e663b73d28c201c579a99780b68d8655f8ad013e569d339d1ee4254268edb7226a3a023a584d9abc7fcb92585964517455cf3afd46b2da395109b815e277bd1970a1499f82516026e94bc51b8d4fba3bed6d9d6cc353ba40216f2b77749b04409aa1835bbdb09e2b25321f450b5e5c8af174338831132823f13b7194975720824317885a8a2480907fdb6c512018b540d263f88ed28bac1f15ff5c211541d134c04d5d7e6de8d22ec5c7e9a36bd70fb8722ca8954aed2ebc02dbb6f17f774b6375bcd8beae2aa9774bd5701b369366fd97cb612f850ad576f1777005461f1585b3019af2a899e57748196cdd48c44ce67356ae7987d27a412a839fbf636401188112a111e42c9e67616a73aaa79f2bccd65e19e4b8f36f30e18fe025a54babc"
RAW_DYN = "6d56d962db300cfb15fd9ae27a89575ff3b1a5fefa110029c9eb1eea58164502e0a18ef9fa4aebd02ddbf9f84a1fcb333db6e5cf9cfa23d7cf0fac46582ed3d06dcb9c3ef3ba667f0e8bedc2627b2de9d739749f693fb63e4fe95cf761346bfbf18d75e0c2f7e7d3a3fd3ca7754fdd6b48d3997a3f15a7f7e13965373cffd94348eddf008307612dbffb2de5717de5f4cc13dc8c8bc1b0c008465e8ee5790d2b01e1db75f366a0c534d88f797a7cb8733ede433a5e7d5acda7efd912e1a7fe1931c5518ef4cea33f96b76216b1222c11891cb59702226332051810710e6d38052241ba8052462ffc11a4ff5029e5e7c8a79f6748ea401ca0c74ff8f2903c9459b27ef4e31139e2210b65182188dbc9c2a398b35a6af4d6974d46314171f6be030ac42a84204e09013ad493a50ccc098ee0270fe3ceb07d812979259cec5199a1aaa18e3a2cbfa185348437e5114849baed8a828e3b6d4e10e6fa6fc6afe01b28184e945c4d396a1b2bdedf51a55355a326e85bd059fe1841350519bd4a602dcd980ded3bd9d2ca66e30ae3e4ea74dd6a57a363b7665f2e434f799598e648381bc6eefc56b1fe4d449547a34b90b5e0b9940fc5402e8400e3e58859c0d6a30f01237ed7993ef0c282e3c36b85d45c4c757948aadc400c7a2a83a4af192a85d8ce17819cebe403c57827107c1052224188c2276aa58147d9b4f44ebd29c0866baa04e6ea540784d26e663b73d28c201c579a99780b68d8655f8ad013e569d339d1ee4254268edb7226a3a023a584d9abc7fcb92585964517455cf3afd46b2da395109b815e277bd1970a1499f82516026e94bc51b8d4fba3bed6d9d6cc353ba40216f2b77749b04409aa1835bbdb09e2b25321f450b5e5c8af174338831132823f13b7194975720824317885a8a2480907fdb6c512018b540d263f88ed28bac1f15ff5c211541d134c04d5d7e6de8d22ec5c7e9a36bd70fb8722ca8954aed2ebc02dbb6f17f774b6375bcd8beae2aa9774bd5701b369366fd97cb612f850ad576f1777005461f1585b3019af2a899e57748196cdd48c44ce67356ae7987d27a412a839fbf636401188112a111e42c9e67616a73aaa79f2bccd65e19e4b8f36f30e18fe02"
Z_FLUSHED = "789c64540b76e3200cbc0a57c30eebd01a43fdd9a63efd6a341276b6efc5312069341ac94c676e617fa630c7f327b4dcdfed8975191e31a43dea7694a7fe4d6b58639eb7b0c7233cea14be8e3c7eaac304b061aed86e393cd22c91dbbea658d4f34f7d99d90ea7584a0c9fb1b5a80e8acec3015987b57e2f8405470222131e04d017ab2419e7ba903f98d2f9e3286d0bb5a4291aed96c7ba1ec34f280740c507d0a086b7e6ea54148c4e8084939e6b2117411568a3fd952d27b3e10826ee14cf54bd7b710d3f095f9f551f590a45602f87159aebfeab0cc5e419855462b5e471153978d49d0f5329fdf7b648ed4dea395c98b7b4f72c1e2e04b73c0941f0a69dee2fef83454b85b74a544bdabbf69482186abf80df0a6b1c005236fd30182adaa538a347b59806a736ee3e86a74d81b5f13680481be7f68c1c1099f85bdb69e07f1f0b571805f95a8dfca04e9dbb5ffd58c8d9f890faad5205a026c567819571bdf8287b0c491147cbf284f78aa99af79078d014459b1f84a34152e82ce30eb02436c83edaba616278412cad97bc4d260bf5a4e375cb748aee4391d92805ea4cc94d47a8478174df407c87b964ecf8b80ce88295f700e501c5f8f05ad399a4c83e1efdd2d839151dd808bfe9cd14fc4770f30fe2a540266e77d7747d27ce769bf614ba253593c1bb20cc792e13223fb1fe030000ffff0297b060f7830b3578e1098977a01a34c321d900186db08086381b29f74334800ace44b80d208b91a313ec7f689802000000ffff2b49cccc512849ad28010091b9595c"
Z_STORED = "780101f0000fff73746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f72656420646174612073746f726564206461746120c9b7585d"
Z_FIXED = "78014bafca2c5028c94855c849acaa5428c884d3051920766e524aa2426a4922989b0cc4f965a9450a45899939c50a2589a50a29f9e90a85a599c9d96005e920c39272f241dce24c8594d41ca0cee292a2d4c45cb0cab4fc0aa83454303d31373751213bb1a02011ac006c3a443009646b52517e791ec458901b2106826c02619006885a102b1568634e7e1ec4fd209742146795e616142be4e7a6a627429d5d90999c5f549a54a9905b0a3214a8066434c869201a6c17dc2960c3208a804602007b9d6c61"
Z_HUFF = "780105c101a2ac280c45c1ad9cad5d350d7982c900f6b75dfd5495d793558da6f7473a4def8f74b23a4d7d3b842d91d5d9ab135f1b0c799b2cdd1c51f8eff6fd24ab535e4fb616fb494ee7b0b6c45cc3d439a2f08987adc57e32d730758a7a17a732c51185f8daa0a877b1d912db887f17e5f56455e3b0b6445627ab7344a1a8777144c1727a8b8ba6f7c75e9dc3da127f77cf49742b62c8db247d8f716f3ffacdaab6c4aac6271e5635caebc91185f8daa0e9fdb1aa2db157e7130ff1b5c1271e365b621bf1efc296c8e97ce2e171feee9e93216f934f3ce47486bc4d9ade1f4d7d3bc4dfdd7332e46df277f79ce4741e67d460d4e071fa8d2d71dd14f52e3c9618f23649df63dcdb8fa6f7c790b7c9a94cb1d912d17d1f71712a53a4ef31eeedc79dd35b5c584e6f716139bdc5c5a94cb1b5d84f6c89216f93558d4f3c782c31e46d92cea94cb1d91296d35b5c5c37d34b17a306a732c590b7c9e31cd69618f236c9e914f52e3c9688af0d0e6b4bac6a94d793bfbbe7e454a688af0da6972e460d365b22baef232ed239a2b0b5d84ffeee9e93ac4e3afd26a733e46d32bd74b157277d8f716f3f5e5b626bb19fcc354c9dd79658d596c8e914f52e365b62fc0fc32722c0"
Z_RLE = "78018dc1010100000883b0ac408ba7b7821b86611886611886611886611886611886611886611886611886611886611886611886611886ed09c3300cc3300cc3300cc3300cc330ec001bdc6375"
Z_LONG = "78daeddddb7283201080e157e1d5d058a511211edad4a7ef2e0b36d3e9652fff6f261925b027736f3f05b7edebe0a37b3f62dedc2d8d6dc1cf79f22e7d0cabdbc218bd9bfdf9e572e8d37a745fae9b537fafbf9cc3eedd91b730a7c5c5a3c6ca12fc7104d9d5ade973f975fe2d3d5d8ac3e85bbeddb783b65d8faf5372cf20276377935a62e857c9b04f9a4f4b0d492e3abdcbc1aab0b2e4cce8a354a64b65dd0a19cf906b92d5877973bd24b17052bd06b1f3b6345cc16d57cda05f25b174aae77f22dd8679f757b53ab9d2b3b559efcb6f16bf4d4cbb94d43a80b25fe2eab5952c37dae950f7da6c96c3cad04fe9c906517e6b3bad2c1b835dd7416b38eda89c9149e9f5dde75cbb6a55957ab5b4b660a329e96a1b52461d5e7baa56b37d5f8b36707de0924db39739b63aa5f3d75b0b687f3ee95d1fcbeb9cdab61ac9fe7f6df16c33b120525e6d7969d3d422344ce9b4fd9f2cc8556e7bc80f00000000000000000000000000000000000000000000000000000000000000000000000000000000000000f8273d2f13e665c2bc4cf8ef97097f03a0280537"
Z_DICT = "78bb9db20b02cb00cba18b2a6420b40000e7430d36"
GZ_MAIN = "1f8b0818d202964902036e616d652e747874006120636f6d6d656e7400cb31e4ca31e2e5ca31e6e2ca31e17adcd8f4b8b10500eb98069814000000"
GZ_ONE = "1f8b0800e80300000003cbcf4b0500f1866c7a03000000"
GZ_TWO = "1f8b0800e803000000032b29cf0700668aca1103000000"
GZ_EMPTY = "1f8b0800e8030000000303000000000000000000"
GZ_TEXT = "1f8b0800e803000004036d950972db500c43aff2af263baaad468a54d96e539fbe041ea965a6338eadbf9004405079defb67d79ef7be5dd6f9cf57fbec96a56b5f2f7dc6eefdb77dccb7f65a1ec3387fb56e5cee5d9b5e6d19aef3fabac4693f46f8f53e38c530c7e2f15cfb6ecabb444478fbf99a96477e3bf13cf5b76eaf374fc3758d1ac0f81e5a6d6cb56a834c85c9b9d8027bc08bcffcbb5f13c35b0c23a17f6fef61693fe6eff6186e53d7844cc73e930abf5ec3f5d3a4c9762af3ecac4b32ac233450ce3e752aa463375d3eba4d3e184370bdcfaeb276c3f848d2964f68fca08417ad2ee31c90b8689cde059ef07bb98460a2aca8ad6fb76e0a8ee0a3133a168be25bd443b1021f8d573f133b61b9406639222e21609ec4daa08f26da1a774aa568a13002c7804ffba51b8cc94543964004630957ca03c1fcc1c9867b8cd81b864dd6046361edf8935f1daab31004c5ffeb5529bdc35613c25f6275aa078d1c01291ae364da7b17232c5c17f5a27f0904c221a8f215533da33ed7e92cdfc9886a44bb40c5462aafa5b0b5aa71555dbce2292633704956f903371bb698c6447fe61b7d51de808f5cc85e5e4a686476a902054e353369074a19b32ce04a75f9b4e9c931e0a3d9145bd7052e6d3378c2b9081b2c829768e1c9c8859c78f8466a32044b938e7ec35695083f8c8cf4b0d6b69744ae203a4828b5651d7633f7ae4b6a6747d294920139150a0dc081c388352d27b50547408eb649dda91e3e2c18f9668f7e00b1aac644b05132975414567a52a81575a6f7ca765023d9d4428fbe1e08f29247e89c0da081832ce40f6453275b3c39e50f70d5192a5b12171244afa8a5fef0b4f72d9027b1105afffc28ac0ba8285ecaa3e0838f0f8fcc0c71bc5832157012a54f0eef1a8f6854b70079c77b2a4632b09a001ba766670c4e4252a1ae3e566b5067f7314f70de654074792d0c5a290ccdb8fd2505141196d145122312c6f5ce3f67fd00496a080000"

def drip(z, raw, step)
  out = "".b
  i = 0
  while i < raw.bytesize
    out << z.inflate(raw.byteslice(i, step))
    i += step
  end
  out
end

def gz_reader(hexstr, **opts)
  Zlib::GzipReader.new(StringIO.new(unhex(hexstr)), **opts)
end

check("Zlib.crc32 of abc", 891568578) { Zlib.crc32("abc") }
check("Zlib.crc32 without arguments", 0) { Zlib.crc32 }
check("Zlib.crc32 of nil", 0) { Zlib.crc32(nil) }
check("Zlib.crc32 with a seed", 871334697) { Zlib.crc32("abc", 5) }
check("Zlib.crc32 of an empty string", 0) { Zlib.crc32("") }
check("Zlib.crc32 continues from a previous value", true) { Zlib.crc32("def", Zlib.crc32("abc")) == Zlib.crc32("abcdef") }
check("Zlib.crc32 of every byte value", 688229491) { Zlib.crc32((0..255).to_a.pack("C*")) }
check("Zlib.crc32 of a 70000 byte string", 304734724) { Zlib.crc32("a" * 70000) }
check("Zlib.crc32 of a multibyte string", 2819314405) { Zlib.crc32("日本語") }
check_raises("Zlib.crc32 of an Integer", TypeError, "no implicit conversion of Integer into String") { Zlib.crc32(123) }

check("Zlib.adler32 of abc", 38600999) { Zlib.adler32("abc") }
check("Zlib.adler32 without arguments", 1) { Zlib.adler32 }
check("Zlib.adler32 of nil", 1) { Zlib.adler32(nil) }
check("Zlib.adler32 with a seed", 39387435) { Zlib.adler32("abc", 5) }
check("Zlib.adler32 of an empty string", 1) { Zlib.adler32("") }
check("Zlib.adler32 continues from a previous value", true) { Zlib.adler32("def", Zlib.adler32("abc")) == Zlib.adler32("abcdef") }
check("Zlib.adler32 of every byte value", 2918612865) { Zlib.adler32((0..255).to_a.pack("C*")) }
check("Zlib.adler32 of a 70000 byte string", 1191879034) { Zlib.adler32("a" * 70000) }
check("Zlib.adler32 of 0xff bytes past the modulus", 2672940644) { Zlib.adler32("\xff".b * 20000) }
check_raises("Zlib.adler32 of an Integer", TypeError, "no implicit conversion of Integer into String") { Zlib.adler32(123) }

check("Zlib.crc_table shape", [256, 0, 1996959894, 755167117]) { t = Zlib.crc_table; [t.size, t[0], t[1], t[255]] }
check("Zlib.crc_table is a fresh copy", true) { Zlib.crc_table.equal?(Zlib.crc_table) == false }
check("Zlib.crc32_combine of two blocks", true) { Zlib.crc32_combine(Zlib.crc32("abc"), Zlib.crc32("defgh"), 5) == Zlib.crc32("abcdefgh") }
check("Zlib.crc32_combine of long blocks", true) { a = "x" * 1000; b = "y" * 5000; Zlib.crc32_combine(Zlib.crc32(a), Zlib.crc32(b), 5000) == Zlib.crc32(a + b) }
check("Zlib.crc32_combine with an empty second block", 891568578) { Zlib.crc32_combine(Zlib.crc32("abc"), 0, 0) }
check("Zlib.adler32_combine of two blocks", true) { Zlib.adler32_combine(Zlib.adler32("abc"), Zlib.adler32("defgh"), 5) == Zlib.adler32("abcdefgh") }
check("Zlib.adler32_combine of long blocks", true) { a = "x" * 1000; b = "y" * 70000; Zlib.adler32_combine(Zlib.adler32(a), Zlib.adler32(b), 70000) == Zlib.adler32(a + b) }
check("Zlib.zlib_version is a dotted version", true) { v = Zlib.zlib_version; v.is_a?(String) && v.split(".").size >= 2 && v.to_i > 0 }

check("Zlib constants", [0, 1, 9, -1, 1, 2, 3, 4, 0, 15, 8, 9, 0, 2, 3, 4]) do
  [Zlib::NO_COMPRESSION, Zlib::BEST_SPEED, Zlib::BEST_COMPRESSION, Zlib::DEFAULT_COMPRESSION, Zlib::FILTERED, Zlib::HUFFMAN_ONLY, Zlib::RLE, Zlib::FIXED, Zlib::DEFAULT_STRATEGY, Zlib::MAX_WBITS, Zlib::DEF_MEM_LEVEL, Zlib::MAX_MEM_LEVEL, Zlib::NO_FLUSH, Zlib::SYNC_FLUSH, Zlib::FULL_FLUSH, Zlib::FINISH]
end
check("Zlib type and OS constants", [0, 1, 1, 2, 3, 255, 3]) { [Zlib::BINARY, Zlib::ASCII, Zlib::TEXT, Zlib::UNKNOWN, Zlib::OS_UNIX, Zlib::OS_UNKNOWN, Zlib::OS_CODE] }
check("Zlib error hierarchy", [StandardError, Zlib::Error, Zlib::Error, Zlib::Error, Zlib::Error, Zlib::Error, Zlib::Error, Zlib::Error, Zlib::Error, Zlib::Error, Zlib::GzipFile::Error, Zlib::GzipFile::Error, Zlib::GzipFile::Error]) do
  [Zlib::Error.superclass, Zlib::StreamEnd.superclass, Zlib::NeedDict.superclass, Zlib::DataError.superclass, Zlib::StreamError.superclass, Zlib::MemError.superclass, Zlib::BufError.superclass, Zlib::VersionError.superclass, Zlib::GzipFile::Error.superclass, Zlib::InProgressError.superclass, Zlib::GzipFile::NoFooter.superclass, Zlib::GzipFile::CRCError.superclass, Zlib::GzipFile::LengthError.superclass]
end

check("Zlib.deflate header of abc by level", %w[789c 7801 7801 785e 785e 785e 785e 789c 78da 78da 78da]) do
  [-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map { |lv| hex(Zlib.deflate("abc", lv).byteslice(0, 2)) }
end
check("Zlib.deflate of abc at level 0 is a stored block", "7801010300fcff616263024d0127") { hex(Zlib.deflate("abc", 0)) }
check("Zlib.deflate of an empty string at level 9", "78da030000000001") { hex(Zlib.deflate("", 9)) }
check("Zlib.deflate ends with the adler32 of the input", [hex([Zlib.adler32(TEXT1)].pack("N"))]) { [hex(Zlib.deflate(TEXT1).byteslice(-4, 4))] }
check("Zlib.deflate result is binary", "ASCII-8BIT") { Zlib.deflate("abc").encoding.to_s }
GC.start
check("Zlib.deflate roundtrips text at every level", true) { (-1..9).all? { |lv| Zlib.inflate(Zlib.deflate(TEXT1, lv)) == TEXT1 } }
check("Zlib.deflate roundtrips every byte value", true) { d = (0..255).to_a.pack("C*") * 5; Zlib.inflate(Zlib.deflate(d)) == d }
check("Zlib.deflate shrinks repetitive text", true) { Zlib.deflate(TEXT1).bytesize < TEXT1.bytesize / 2 }
GC.start
check("Zlib.deflate roundtrips data longer than the window", true) { Zlib.inflate(Zlib.deflate(LONG)) == LONG }
check("Zlib.deflate shrinks a long run", true) { Zlib.deflate("q" * 50000).bytesize < 400 }
check("Zlib.deflate roundtrips an empty string", "") { Zlib.inflate(Zlib.deflate("")) }
check("Zlib.deflate roundtrips multibyte text", "日本語のテキスト") { Zlib.inflate(Zlib.deflate("日本語のテキスト")).force_encoding("UTF-8") }
check_raises("Zlib.deflate with a bad level", Zlib::StreamError, "stream error") { Zlib.deflate("abc", 12) }
check_raises("Zlib.deflate of nil", TypeError, "no implicit conversion of nil into String") { Zlib.deflate(nil) }
check_raises("Zlib.deflate of an Integer", TypeError, "no implicit conversion of Integer into String") { Zlib.deflate(1) }
check("Zlib::Deflate.deflate of abc", hex(Zlib.deflate("abc"))) { hex(Zlib::Deflate.deflate("abc")) }
check("Zlib::Deflate.deflate with a level", "7801010300fcff616263024d0127") { hex(Zlib::Deflate.deflate("abc", 0)) }
check("Zlib::Deflate.deflate roundtrips", true) { Zlib.inflate(Zlib::Deflate.deflate(TEXT2, 3)) == TEXT2 }

check("Zlib.inflate of a CRuby dynamic Huffman stream", true) { Zlib.inflate(unhex(Z_DYN6)) == TEXT1 }
check("Zlib.inflate of a CRuby level 9 stream", true) { Zlib.inflate(unhex(Z_DYN9)) == TEXT1 }
check("Zlib.inflate of a CRuby stored block", true) { Zlib.inflate(unhex(Z_STORED)) == "stored data " * 20 }
check("Zlib.inflate of a CRuby fixed Huffman stream", true) { Zlib.inflate(unhex(Z_FIXED)) == TEXT2[0, 300] }
check("Zlib.inflate of a CRuby Huffman only stream", true) { Zlib.inflate(unhex(Z_HUFF)) == TEXT2[0, 800] }
check("Zlib.inflate of a CRuby RLE stream", true) { Zlib.inflate(unhex(Z_RLE)) == "abc" * 50 + "z" * 40 + "abc" * 20 }
check("Zlib.inflate of a CRuby stream with far matches", true) { Zlib.inflate(unhex(Z_LONG)) == LONG }
check("Zlib.inflate of a CRuby stream with flushed blocks", true) { Zlib.inflate(unhex(Z_FLUSHED)) == TEXT2 + "tail text" }
check("Zlib.inflate of hello world", "hello world") { Zlib.inflate(unhex(HELLO)) }
check("Zlib.inflate result is binary", "ASCII-8BIT") { Zlib.inflate(unhex(HELLO)).encoding.to_s }
check("Zlib.inflate ignores trailing data", "hello world") { Zlib.inflate(unhex(HELLO) + "TRAILING") }
check_raises("Zlib.inflate of garbage", Zlib::DataError, "incorrect header check") { Zlib.inflate("garbage!") }
check_raises("Zlib.inflate of an empty string", Zlib::BufError, "buffer error") { Zlib.inflate("") }
check_raises("Zlib.inflate of a truncated stream", Zlib::BufError, "buffer error") { Zlib.inflate(unhex(HELLO).byteslice(0, 6)) }
check_raises("Zlib.inflate with a bad adler32", Zlib::DataError, "incorrect data check") { Zlib.inflate(unhex(HELLO[0, HELLO.size - 2] + "5e")) }
check_raises("Zlib.inflate with an invalid block type", Zlib::DataError, "invalid block type") { Zlib.inflate(unhex("789c" + "07" + HELLO[6..])) }
check_raises("Zlib.inflate with bad stored lengths", Zlib::DataError, "invalid stored block lengths") { Zlib.inflate(unhex("78010105000000")) }
check_raises("Zlib.inflate with an unknown method", Zlib::DataError, "unknown compression method") { Zlib.inflate(unhex("7918")) }
check_raises("Zlib.inflate with a window too large", Zlib::DataError, "invalid window size") { Zlib.inflate(unhex("881c")) }
check_raises("Zlib.inflate with too many length symbols", Zlib::DataError, "too many length or distance symbols") { Zlib::Inflate.new(-15).inflate(unhex("f50000")) }
check_raises("Zlib.inflate of a stream needing a dictionary", Zlib::NeedDict, "need dictionary") { Zlib.inflate(unhex(Z_DICT)) }
check_raises("Zlib.inflate of nil", TypeError, "no implicit conversion of nil into String") { Zlib.inflate(nil) }
check("Zlib::Inflate.inflate of a CRuby stream", true) { Zlib::Inflate.inflate(unhex(Z_DYN6)) == TEXT1 }
check_raises("Zlib::Inflate.inflate of a truncated stream", Zlib::BufError, "buffer error") { Zlib::Inflate.inflate(unhex(Z_DYN6).byteslice(0, 300)) }

GC.start

dz = Zlib::Deflate.new
check("Zlib::Deflate#deflate writes the header at once", "789c") { hex(dz.deflate("abc")) }
check("Zlib::ZStream#total_in of a Deflate", 3) { dz.total_in }
check("Zlib::ZStream#adler of a Deflate", 38600999) { dz.adler }
sync_out = dz.deflate("def", Zlib::SYNC_FLUSH)
check("Zlib::Deflate#deflate SYNC_FLUSH ends with an empty stored block", "0000ffff") { hex(sync_out.byteslice(-4, 4)) }
check("Zlib::ZStream#total_out of a Deflate counts every byte returned", 14) { dz.total_out }
check("Zlib::ZStream#data_type of a Deflate after a flush of text", Zlib::TEXT) { dz.data_type }
fin_out = dz.deflate("ghi", Zlib::FINISH)
check("Zlib::ZStream#finished? of a Deflate after FINISH", true) { dz.finished? }
check("Zlib::ZStream#stream_end? of a Deflate after FINISH", true) { dz.stream_end? }
check("Zlib::Deflate#deflate pieces form one stream", "abcdefghi") { Zlib.inflate("x\x9c".b + sync_out + fin_out) }
check("Zlib::ZStream#total_out of a Deflate after FINISH", 2 + sync_out.bytesize + fin_out.bytesize) { dz.total_out }
check("Zlib::ZStream#total_in of a finished Deflate", 9) { dz.total_in }
check_raises("Zlib::Deflate#deflate after FINISH", Zlib::StreamError, "stream error") { dz.deflate("x") }
check("Zlib::ZStream#close of a Deflate", nil) { dz.close }
check("Zlib::ZStream#closed? after close", true) { dz.closed? }
check("Zlib::ZStream#ended? after close", true) { dz.ended? }
check_raises("Zlib::ZStream#total_in after close", Zlib::Error, "stream is not ready") { dz.total_in }
check_raises("Zlib::ZStream#close twice", Zlib::Error, "stream is not ready") { dz.close }

dz = Zlib::Deflate.new
check("Zlib::ZStream#avail_in of a Deflate", 0) { dz.avail_in }
check("Zlib::ZStream#avail_out of a Deflate", 0) { dz.avail_out }
check("Zlib::ZStream#avail_out= of a Deflate", 100) { dz.avail_out = 100 }
check("Zlib::ZStream#avail_out after avail_out=", 100) { dz.avail_out }
check("Zlib::ZStream#data_type of a fresh Deflate", Zlib::UNKNOWN) { dz.data_type }
check("Zlib::ZStream#adler of a fresh Deflate", 1) { dz.adler }
check("Zlib::ZStream#finished? of a fresh Deflate", false) { dz.finished? }
check("Zlib::ZStream#flush_next_in of a Deflate", "") { dz.flush_next_in }
check("Zlib::Deflate#<< returns the stream", true) { dz.<<("abc").equal?(dz) }
check("Zlib::ZStream#flush_next_out takes the pending header", "789c") { hex(dz.flush_next_out) }
check("Zlib::ZStream#flush_next_out is empty the second time", "") { dz.flush_next_out }
check("Zlib::ZStream#finish of a Deflate", hex([Zlib.adler32("abc")].pack("N"))) { hex(dz.finish.byteslice(-4, 4)) }
check("Zlib::ZStream#reset of a Deflate", [nil, 0, 0, 1, false]) { [dz.reset, dz.total_in, dz.total_out, dz.adler, dz.finished?] }
check("Zlib::ZStream#end of a Deflate", [nil, true]) { [dz.end, dz.closed?] }

check("Zlib::Deflate#flush on a fresh stream", "789c000000ffff") { hex(Zlib::Deflate.new.flush) }
check("Zlib::Deflate#flush with FINISH ends the stream", true) { z = Zlib::Deflate.new; z.flush(Zlib::FINISH); z.finished? }
check("Zlib::Deflate#flush with NO_FLUSH returns only buffered output", "789c") { z = Zlib::Deflate.new; z << "abc"; hex(z.flush(Zlib::NO_FLUSH)) }
check("Zlib::Deflate#deflate with FULL_FLUSH keeps the stream valid", "abcdef") do
  z = Zlib::Deflate.new
  a = z.deflate("abc", Zlib::FULL_FLUSH)
  b = z.deflate("def", Zlib::FINISH)
  Zlib.inflate(a + b)
end
check("Zlib::Deflate#deflate yields the output to a block", [nil, true]) do
  chunks = []
  r = Zlib::Deflate.new.deflate("abc", Zlib::FINISH) { |c| chunks << c }
  [r, Zlib.inflate(chunks.join) == "abc"]
end
check("Zlib::Deflate#deflate of many small pieces", true) do
  z = Zlib::Deflate.new
  out = "".b
  TEXT1.each_char { |c| out << z.deflate(c) }
  out << z.finish
  Zlib.inflate(out) == TEXT1
end
GC.start
check("Zlib::Deflate#deflate of a large input in one call", true) { Zlib.inflate(Zlib::Deflate.new.deflate(TEXT1 * 12, Zlib::FINISH)) == TEXT1 * 12 }
check("Zlib::Deflate#deflate of incompressible data stays near its size", true) do
  x = 7
  d = "".b
  4000.times { x = (x * 1103515245 + 12345) & 0x7fffffff; d << ((x >> 16) & 255).chr }
  c = Zlib::Deflate.deflate(d)
  c.bytesize < d.bytesize + 40 && Zlib.inflate(c) == d
end
check("Zlib::Deflate#deflate with HUFFMAN_ONLY", true) { z = Zlib::Deflate.new(6, 15, 8, Zlib::HUFFMAN_ONLY); Zlib.inflate(z.deflate(TEXT1, Zlib::FINISH)) == TEXT1 }
check("Zlib::Deflate#deflate with RLE", true) { z = Zlib::Deflate.new(6, 15, 8, Zlib::RLE); Zlib.inflate(z.deflate("abc" * 50 + "z" * 90, Zlib::FINISH)) == "abc" * 50 + "z" * 90 }
check("Zlib::Deflate#deflate with FILTERED and FIXED", true) { [Zlib::FILTERED, Zlib::FIXED].all? { |st| Zlib.inflate(Zlib::Deflate.new(6, 15, 8, st).deflate(TEXT2, Zlib::FINISH)) == TEXT2 } }
check("Zlib::Deflate#deflate raw", [true, 1]) do
  z = Zlib::Deflate.new(6, -15)
  raw = z.deflate(TEXT1, Zlib::FINISH)
  [Zlib::Inflate.new(-15).inflate(raw) == TEXT1, z.adler]
end
check("Zlib::Deflate#deflate gzip wrapper", ["1f8b08", "00", true, true]) do
  z = Zlib::Deflate.new(6, 31)
  g = z.deflate(TEXT1, Zlib::FINISH)
  [hex(g.byteslice(0, 3)), hex(g.byteslice(8, 1)), Zlib.gunzip(g) == TEXT1, z.adler == Zlib.crc32(TEXT1)]
end
check_raises("Zlib::Deflate.new with a bad level", Zlib::StreamError, "stream error") { Zlib::Deflate.new(10) }
check_raises("Zlib::Deflate.new with a bad window", Zlib::StreamError, "stream error") { Zlib::Deflate.new(6, 7) }

zd = Zlib::Deflate.new
check("Zlib::Deflate#set_dictionary returns the dictionary", "hello world dictionary words") { zd.set_dictionary("hello world dictionary words") }
dict_out = zd.deflate("hello dictionary words hello world", Zlib::FINISH)
check("Zlib::Deflate#set_dictionary sets the FDICT header", ["78bb", hex([Zlib.adler32("hello world dictionary words")].pack("N"))]) { [hex(dict_out.byteslice(0, 2)), hex(dict_out.byteslice(2, 4))] }
check("Zlib::Inflate#add_dictionary lets the stream be read", "hello dictionary words hello world") do
  z = Zlib::Inflate.new
  z.add_dictionary("hello world dictionary words")
  z.inflate(dict_out)
end
check("Zlib::Inflate#set_dictionary after NeedDict", ["hello world dictionary words", "hello dictionary words hello world"]) do
  z = Zlib::Inflate.new
  begin
    z.inflate(unhex(Z_DICT))
  rescue Zlib::NeedDict
    nil
  end
  [z.set_dictionary("hello world dictionary words"), z.inflate("")]
end
check_raises("Zlib::Inflate#set_dictionary with the wrong dictionary", Zlib::DataError, "data error") do
  z = Zlib::Inflate.new
  begin
    z.inflate(unhex(Z_DICT))
  rescue Zlib::NeedDict
    nil
  end
  z.set_dictionary("another dictionary")
end
check("Zlib::Inflate#add_dictionary returns the stream", true) { z = Zlib::Inflate.new; z.add_dictionary("x").equal?(z) }
check("Zlib::Deflate#set_dictionary with a raw stream", "abcabcabc") do
  z = Zlib::Deflate.new(6, -15)
  z.set_dictionary("abcabc")
  raw = z.deflate("abcabcabc", Zlib::FINISH)
  i = Zlib::Inflate.new(-15)
  i.set_dictionary("abcabc")
  i.inflate(raw)
end
check_raises("Zlib::Deflate#set_dictionary after data", Zlib::StreamError, "stream error") { z = Zlib::Deflate.new; z.deflate("abc"); z.set_dictionary("abc") }

GC.start

check("Zlib::Inflate#inflate of a dynamic stream", true) { z = Zlib::Inflate.new; z.inflate(unhex(Z_DYN6)) == TEXT1 }
check("Zlib::Inflate#inflate fed one byte at a time", true) { z = Zlib::Inflate.new; drip(z, unhex(Z_DYN6), 1) == TEXT1 && z.finished? }
check("Zlib::Inflate#inflate fed seven bytes at a time", true) { z = Zlib::Inflate.new; drip(z, unhex(Z_DYN9), 7) == TEXT1 && z.finished? }
check("Zlib::Inflate#inflate fed flushed blocks in pieces", true) { z = Zlib::Inflate.new; drip(z, unhex(Z_FLUSHED), 13) == TEXT2 + "tail text" }
check("Zlib::Inflate#inflate fed far matches in pieces", true) { z = Zlib::Inflate.new; drip(z, unhex(Z_LONG), 3) == LONG }
check("Zlib::Inflate#inflate of a stored block in pieces", true) { z = Zlib::Inflate.new; drip(z, unhex(Z_STORED), 5) == "stored data " * 20 }
check("Zlib::Inflate#inflate of a partial stream", ["hel", false, 6]) do
  z = Zlib::Inflate.new
  r = z.inflate(unhex(HELLO).byteslice(0, 6))
  [r, z.finished?, z.total_in]
end
check("Zlib::Inflate#inflate continues a partial stream", "lo world") do
  z = Zlib::Inflate.new
  z.inflate(unhex(HELLO).byteslice(0, 6))
  z.inflate(unhex(HELLO).byteslice(6, 100))
end
check("Zlib::Inflate#inflate with trailing data keeps it in the buffer", ["hello world", true, 19, "TRAILING", 0]) do
  z = Zlib::Inflate.new
  r = z.inflate(unhex(HELLO) + "TRAILING")
  [r, z.finished?, z.total_in, z.flush_next_out, z.avail_in]
end
check("Zlib::Inflate#inflate after the end appends to the buffer", ["", "MORE"]) do
  z = Zlib::Inflate.new
  z.inflate(unhex(HELLO))
  [z.inflate("MORE"), z.flush_next_out]
end
check("Zlib::Inflate#inflate yields the output to a block", [nil, ["hello world"]]) do
  chunks = []
  r = Zlib::Inflate.new.inflate(unhex(HELLO)) { |c| chunks << c }
  [r, chunks]
end
check_raises("Zlib::Inflate#inflate of nil on a fresh stream", Zlib::BufError, "buffer error") { Zlib::Inflate.new.inflate(nil) }
check_raises("Zlib::Inflate#inflate of garbage", Zlib::DataError, "incorrect header check") { Zlib::Inflate.new.inflate("zz") }
check("Zlib::Inflate#<< returns the stream", true) { z = Zlib::Inflate.new; z.<<(unhex(HELLO)).equal?(z) }
check("Zlib::Inflate#<< buffers the output for finish", "hello world") { z = Zlib::Inflate.new; z << unhex(HELLO); z.finish }
check("Zlib::Inflate#<< in pieces then flush_next_out", true) do
  z = Zlib::Inflate.new
  raw = unhex(Z_DYN6)
  i = 0
  while i < raw.bytesize
    z << raw.byteslice(i, 100)
    i += 100
  end
  z.flush_next_out == TEXT1
end
check_raises("Zlib::ZStream#finish of a truncated Inflate", Zlib::BufError, "buffer error") { z = Zlib::Inflate.new; z << unhex(HELLO).byteslice(0, 6); z.finish }
check("Zlib::ZStream#finish of an Inflate", "") { z = Zlib::Inflate.new; z.inflate(unhex(HELLO)); z.finish }

zi = Zlib::Inflate.new
check("Zlib::ZStream#adler of a fresh Inflate", 1) { zi.adler }
check("Zlib::ZStream#avail_in of a fresh Inflate", 0) { zi.avail_in }
check("Zlib::ZStream#avail_out of a fresh Inflate", 0) { zi.avail_out }
check("Zlib::ZStream#avail_out= of an Inflate", 5) { zi.avail_out = 5 }
check("Zlib::ZStream#data_type of a fresh Inflate", 0) { zi.data_type }
check("Zlib::ZStream#total_in of a fresh Inflate", 0) { zi.total_in }
check("Zlib::ZStream#total_out of a fresh Inflate", 0) { zi.total_out }
check("Zlib::ZStream#finished? of a fresh Inflate", false) { zi.finished? }
check("Zlib::ZStream#stream_end? of a fresh Inflate", false) { zi.stream_end? }
zi.inflate(unhex(HELLO))
check("Zlib::ZStream#adler of a finished Inflate", Zlib.adler32("hello world")) { zi.adler }
check("Zlib::ZStream#total_in of a finished Inflate", 19) { zi.total_in }
check("Zlib::ZStream#total_out of a finished Inflate", 11) { zi.total_out }
check("Zlib::ZStream#data_type of a finished Inflate", 64) { zi.data_type }
check("Zlib::ZStream#stream_end? of a finished Inflate", true) { zi.stream_end? }
check("Zlib::ZStream#reset of an Inflate", [nil, 0, 0, false]) { [zi.reset, zi.total_in, zi.total_out, zi.finished?] }
check("Zlib::ZStream#flush_next_in of an Inflate", ["", true, 0]) do
  z = Zlib::Inflate.new
  a = z.flush_next_in
  raw = unhex(Z_DICT)
  begin
    z.inflate(raw)
  rescue Zlib::NeedDict
    nil
  end
  [a, z.flush_next_in == raw.byteslice(6, raw.bytesize - 6), z.avail_in]
end
check("Zlib::ZStream#avail_in of an Inflate waiting for a dictionary", true) do
  raw = unhex(Z_DICT)
  z = Zlib::Inflate.new
  begin
    z.inflate(raw)
  rescue Zlib::NeedDict
    nil
  end
  z.avail_in == raw.bytesize - 6
end
check("Zlib::ZStream#ended? of an Inflate", [false, nil, true]) { z = Zlib::Inflate.new; [z.ended?, z.end, z.ended?] }
check("Zlib::ZStream#close of an Inflate", [nil, true]) { z = Zlib::Inflate.new; [z.close, z.closed?] }
check_raises("Zlib::Inflate#inflate after close", Zlib::Error, "stream is not ready") { z = Zlib::Inflate.new; z.close; z.inflate("x") }
check("Zlib::Inflate#sync with no marker", [false, false]) { z = Zlib::Inflate.new; [z.sync("abc"), z.sync_point?] }
check("Zlib::Inflate#sync_point? of a fresh stream", false) { Zlib::Inflate.new.sync_point? }
check("Zlib::Inflate#sync finds a flush marker", [true, 27, 0]) do
  z = Zlib::Inflate.new
  stored = unhex("7801000b00f4ff73746f726564206f6e6520000000ffff")
  [z.sync("zzzz" + stored), z.total_in, z.avail_in]
end
check("Zlib::Inflate#inflate of a sync flushed stored stream", ["stored one ", false]) do
  z = Zlib::Inflate.new
  [z.inflate(unhex("7801000b00f4ff73746f726564206f6e6520000000ffff")), z.sync_point?]
end
check("Zlib::Inflate with window bits for raw, gzip and auto", ["raw data", "gz data", "gz data", "zlib data"]) do
  raw = Zlib::Deflate.new(6, -15).deflate("raw data", Zlib::FINISH)
  [Zlib::Inflate.new(-15).inflate(raw), Zlib::Inflate.new(31).inflate(Zlib.gzip("gz data")), Zlib::Inflate.new(47).inflate(Zlib.gzip("gz data")), Zlib::Inflate.new(47).inflate(Zlib.deflate("zlib data"))]
end
check("Zlib::ZStream#adler of a gzip Inflate is the crc32", [Zlib.crc32("gz data"), 7]) { z = Zlib::Inflate.new(31); z.inflate(Zlib.gzip("gz data")); [z.adler, z.total_out] }
check("Zlib::ZStream#adler of a raw Inflate", [0, 8, 10]) do
  raw = Zlib::Deflate.new(6, -15).deflate("raw data", Zlib::FINISH)
  z = Zlib::Inflate.new(-15)
  z.inflate(raw)
  [z.adler, z.total_out, z.total_in == raw.bytesize ? 10 : 0]
end
check_raises("Zlib::Inflate.new with a bad window", Zlib::StreamError, "stream error") { Zlib::Inflate.new(99) }

GC.start

check("Zlib.gzip header", ["1f8b0800", "0003"]) { g = Zlib.gzip("hello"); [hex(g.byteslice(0, 4)), hex(g.byteslice(8, 2))] }
check("Zlib.gzip levels set the extra flags", ["0203", "0403", "0003"]) { [9, 1, 6].map { |lv| hex(Zlib.gzip("hello", level: lv).byteslice(8, 2)) } }
check("Zlib.gzip footer", "86a6103605000000") { hex(Zlib.gzip("hello").byteslice(-8, 8)) }
check("Zlib.gzip roundtrips", true) { Zlib.gunzip(Zlib.gzip(TEXT1)) == TEXT1 }
check("Zlib.gzip with a strategy", true) { Zlib.gunzip(Zlib.gzip(TEXT1, level: 6, strategy: Zlib::HUFFMAN_ONLY)) == TEXT1 }
check("Zlib.gzip result is binary", "ASCII-8BIT") { Zlib.gzip("x").encoding.to_s }
check("Zlib.gunzip of a CRuby stream", MAIN.b) { Zlib.gunzip(unhex(GZ_MAIN)) }
check("Zlib.gunzip result is binary", "ASCII-8BIT") { Zlib.gunzip(unhex(GZ_MAIN)).encoding.to_s }
check("Zlib.gunzip ignores trailing data", "one") { Zlib.gunzip(unhex(GZ_ONE) + "x") }
check("Zlib.gunzip of an empty member", "") { Zlib.gunzip(unhex(GZ_EMPTY)) }
check("Zlib.gunzip of text", true) { Zlib.gunzip(unhex(GZ_TEXT)) == words_text(400, 5) }
check_raises("Zlib.gunzip of a short string", Zlib::GzipFile::Error, "unexpected end of string") { Zlib.gunzip("junk") }
check_raises("Zlib.gunzip of a bad magic", Zlib::GzipFile::Error, "not in gzip format") { Zlib.gunzip("junkjunkjunkjunk") }
check_raises("Zlib.gunzip of a truncated body", Zlib::GzipFile::Error, "unexpected end of file") { g = unhex(GZ_TEXT); Zlib.gunzip(g.byteslice(0, 40)) }
check_raises("Zlib.gunzip of a truncated footer", Zlib::GzipFile::Error, "unexpected end of string") { g = unhex(GZ_ONE); Zlib.gunzip(g.byteslice(0, g.bytesize - 3)) }
check_raises("Zlib.gunzip with a bad crc", Zlib::GzipFile::CRCError, "invalid compressed data -- crc error") do
  g = unhex(GZ_ONE)
  g.setbyte(g.bytesize - 5, g.getbyte(g.bytesize - 5) ^ 1)
  Zlib.gunzip(g)
end
check_raises("Zlib.gunzip with a bad length", Zlib::GzipFile::LengthError, "invalid compressed data -- length error") do
  g = unhex(GZ_ONE)
  g.setbyte(g.bytesize - 1, g.getbyte(g.bytesize - 1) ^ 1)
  Zlib.gunzip(g)
end

gw_io = StringIO.new("".b)
gw = Zlib::GzipWriter.new(gw_io)
check("Zlib::GzipFile#level of a default writer", -1) { gw.level }
check("Zlib::GzipFile#os_code of a writer", 3) { gw.os_code }
check("Zlib::GzipFile#mtime of a new writer", 0) { gw.mtime.to_i }
check("Zlib::GzipFile#orig_name of a new writer", nil) { gw.orig_name }
check("Zlib::GzipFile#comment of a new writer", nil) { gw.comment }
check("Zlib::GzipFile#closed? of a new writer", false) { gw.closed? }
check("Zlib::GzipFile#sync of a new writer", false) { gw.sync }
check("Zlib::GzipFile#sync= of a writer", [true, true]) { [(gw.sync = true), gw.sync] }
gw.sync = false
check("Zlib::GzipWriter#pos of a new writer", [0, 0]) { [gw.pos, gw.tell] }
check("Zlib::GzipFile#to_io returns the wrapped io", true) { gw.to_io.equal?(gw_io) }
check("Zlib::GzipWriter#write returns the byte count", 6) { gw.write("abc", "def") }
check("Zlib::GzipWriter#pos counts the bytes written", [6, 6]) { [gw.pos, gw.tell] }
check("Zlib::GzipWriter#<< returns the writer", true) { gw.<<("g").equal?(gw) }
check("Zlib::GzipWriter#print", nil) { gw.print("a", "b") }
check("Zlib::GzipWriter#puts", nil) { gw.puts("line", ["x", ["y"]]) }
check("Zlib::GzipWriter#printf", nil) { gw.printf("%d-%s", 1, "z") }
check("Zlib::GzipWriter#putc of an Integer", 65) { gw.putc(65) }
check("Zlib::GzipWriter#putc of a String", "BC") { gw.putc("BC") }
check("Zlib::GzipWriter#pos after several writes", 23) { gw.pos }
check("Zlib::GzipWriter#tell after several writes", 23) { gw.tell }
check("Zlib::GzipWriter#flush returns the writer", true) { gw.flush.equal?(gw) }
check("Zlib::GzipWriter#flush writes the header and a sync marker", ["1f8b0800", "0003", "0000ffff"]) { [hex(gw_io.string.byteslice(0, 4)), hex(gw_io.string.byteslice(8, 2)), hex(gw_io.string.byteslice(-4, 4))] }
check_raises("Zlib::GzipWriter#mtime= after the header", Zlib::GzipFile::Error, "header is already written") { gw.mtime = 5 }
check_raises("Zlib::GzipWriter#orig_name= after the header", Zlib::GzipFile::Error, "header is already written") { gw.orig_name = "x" }
check_raises("Zlib::GzipWriter#comment= after the header", Zlib::GzipFile::Error, "header is already written") { gw.comment = "x" }
check("Zlib::GzipFile#crc of a writer", Zlib.crc32("abcdefgabline\nx\ny\n1-zAB")) { gw.crc }
check("Zlib::GzipFile#close returns the io", [true, true]) { r = gw.close; [r.equal?(gw_io), gw.closed?] }
check("Zlib::GzipWriter output is readable", "abcdefgabline\nx\ny\n1-zAB") { Zlib.gunzip(gw_io.string) }
check_raises("Zlib::GzipWriter#write after close", Zlib::GzipFile::Error, "closed gzip stream") { gw.write("x") }
check("Zlib::GzipFile#close of a closed writer", nil) { gw.close }
check_raises("Zlib::GzipFile#finish of a closed writer", Zlib::GzipFile::Error, "closed gzip stream") { gw.finish }
check_raises("Zlib::GzipFile#level of a closed writer", Zlib::GzipFile::Error, "closed gzip stream") { gw.level }

io = StringIO.new("".b)
w = Zlib::GzipWriter.new(io, 9)
w.mtime = 1234567890
w.orig_name = "name.txt"
w.comment = "a comment"
check("Zlib::GzipWriter#mtime= is returned by mtime", 1234567890) { w.mtime.to_i }
check("Zlib::GzipFile#orig_name of a named writer", "name.txt") { w.orig_name }
check("Zlib::GzipFile#comment of a commented writer", "a comment") { w.comment }
w.write(MAIN)
check("Zlib::GzipFile#finish leaves the io open", [true, false]) { [w.finish.equal?(io), io.closed?] }
check("Zlib::GzipWriter header with a name and a comment", "1f8b0818d20296490203" + "6e616d652e74787400" + "6120636f6d6d656e7400") { hex(io.string.byteslice(0, 29)) }
check("Zlib::GzipWriter footer", [hex([Zlib.crc32(MAIN)].pack("V")), hex([MAIN.bytesize].pack("V"))]) { [hex(io.string.byteslice(-8, 4)), hex(io.string.byteslice(-4, 4))] }
check("Zlib::GzipWriter output roundtrips", MAIN.b) { Zlib.gunzip(io.string) }
check("Zlib::GzipWriter level 1", [1, 0]) { w1 = Zlib::GzipWriter.new(StringIO.new("".b), 1); [w1.level, w1.write("")] }
check("Zlib::GzipWriter level 0 stores", [0, "010300fcff616263"]) { io0 = StringIO.new("".b); w0 = Zlib::GzipWriter.new(io0, 0); lv = w0.level; w0.write("abc"); w0.close; [lv, hex(io0.string.byteslice(10, 8))] }
check_raises("Zlib::GzipWriter.new with a bad level", Zlib::StreamError, "stream error") { Zlib::GzipWriter.new(StringIO.new("".b), 10) }
check("Zlib::GzipWriter with a sync writer", true) { sio = StringIO.new("".b); sw = Zlib::GzipWriter.new(sio); sw.sync = true; sw.write("abc"); sw.close; Zlib.gunzip(sio.string) == "abc" }
check("Zlib::GzipWriter on an object with only write", "sink") do
  sink = Object.new
  buf = "".b
  sink.define_singleton_method(:write) { |s| buf << s; s.bytesize }
  sw = Zlib::GzipWriter.new(sink)
  sw.write("sink")
  sw.close
  Zlib.gunzip(buf)
end
check("Zlib::GzipWriter roundtrips a large text", true) { sio = StringIO.new("".b); sw = Zlib::GzipWriter.new(sio); sw.write(TEXT1 * 6); sw.close; Zlib.gunzip(sio.string) == TEXT1 * 6 }
check("Zlib::GzipWriter#write of non strings", 6) { sio = StringIO.new("".b); sw = Zlib::GzipWriter.new(sio); n = sw.write(123, :sym); sw.close; n }
check("Zlib::GzipWriter#puts without arguments and with nil", "\n\nx\n") { sio = StringIO.new("".b); sw = Zlib::GzipWriter.new(sio); sw.puts; sw.puts(nil); sw.puts("x"); sw.close; Zlib.gunzip(sio.string) }
check("Zlib::GzipFile.wrap with a block returns the block value", [42, true]) do
  sio = StringIO.new("".b)
  r = Zlib::GzipWriter.wrap(sio) { |g| g.write("wrapped"); 42 }
  [r, sio.closed?]
end
check("Zlib::GzipFile.wrap without a block returns the object", [Zlib::GzipWriter, false]) { g = Zlib::GzipWriter.wrap(StringIO.new("".b)); [g.class, g.closed?] }
check("Zlib::GzipFile.wrap closes a reader", [true, "rd"]) do
  src = StringIO.new(Zlib.gzip("rd"))
  v = Zlib::GzipReader.wrap(src) { |g| g.read }
  [src.closed?, v]
end

GC.start

gr = gz_reader(GZ_MAIN)
check("Zlib::GzipFile#mtime of a reader", 1234567890) { gr.mtime.to_i }
check("Zlib::GzipFile#orig_name of a reader", "name.txt") { gr.orig_name }
check("Zlib::GzipFile#comment of a reader", "a comment") { gr.comment }
check("Zlib::GzipFile#level of a reader", 9) { gr.level }
check("Zlib::GzipFile#os_code of a reader", 3) { gr.os_code }
check("Zlib::GzipFile#crc before reading", 0) { gr.crc }
check("Zlib::GzipReader#lineno before reading", 0) { gr.lineno }
check("Zlib::GzipReader#eof? before reading", false) { gr.eof? }
check("Zlib::GzipReader#eof of a fresh reader", false) { gr.eof }
check("Zlib::GzipReader#pos of a fresh reader", [0, 0]) { [gr.pos, gr.tell] }
check("Zlib::GzipReader#external_encoding", "UTF-8") { gr.external_encoding.to_s }
check("Zlib::GzipReader#read", MAIN) { gr.read }
check("Zlib::GzipFile#crc after reading", Zlib.crc32(MAIN)) { gr.crc }
check("Zlib::GzipReader#eof? after reading", true) { gr.eof? }
check("Zlib::GzipReader#pos after reading", MAIN.bytesize) { gr.pos }
check("Zlib::GzipReader#tell after reading", MAIN.bytesize) { gr.tell }
check("Zlib::GzipReader#unused after reading a clean member", nil) { gr.unused }
check("Zlib::GzipReader#read at the end", ["", nil, ""]) { [gr.read, gr.read(3), gr.read(0)] }
check("Zlib::GzipReader#read encoding", "UTF-8") { gr.rewind; gr.read.encoding.to_s }
check("Zlib::GzipReader#read with a length is binary", ["l1\nl", "ASCII-8BIT"]) { gr.rewind; s = gr.read(4); [s, s.encoding.to_s] }
check("Zlib::GzipReader#read with a buffer", ["l1", "l1"]) { gr.rewind; buf = +""; r = gr.read(2, buf); [r, buf] }
check_raises("Zlib::GzipReader#read with a negative length", ArgumentError, "negative length -1 given") { gr.read(-1) }
check("Zlib::GzipReader#rewind", [0, 0, 0]) { gr.read(5); [gr.rewind, gr.pos, gr.lineno] }
check("Zlib::GzipReader#gets", ["l1\n", 1]) { [gr.gets, gr.lineno] }
check("Zlib::GzipReader#gets with a separator", "l2\r\n") { gr.gets("\r\n") }
check("Zlib::GzipReader#gets with a limit", ["l3\n", "\n"]) { gr.rewind; gr.gets; gr.gets; [gr.gets(3), gr.gets] }
check("Zlib::GzipReader#gets of the rest with nil", ["l4\nあい", nil]) { [gr.gets(nil), gr.gets] }
check("Zlib::GzipReader#gets in paragraph mode", ["l1\nl2\r\nl3\n\n", "l4\nあい"]) { gr.rewind; [gr.gets(""), gr.gets("")] }
check("Zlib::GzipReader#lineno=", 10) { gr.lineno = 10; gr.lineno }
check("Zlib::GzipReader#readline", ["l1\n", "l2\r\n"]) { gr.rewind; [gr.readline, gr.readline] }
check_raises("Zlib::GzipReader#readline at the end", EOFError, "end of file reached") { gr.read; gr.readline }
check("Zlib::GzipReader#readlines", ["l1\n", "l2\r\n", "l3\n", "\n", "l4\n", "あい"]) { gr.rewind; gr.readlines }
check("Zlib::GzipReader#each_line", ["l1\n", "l2\r\n", "l3\n", "\n", "l4\n", "あい"]) { gr.rewind; lines = []; gr.each_line { |l| lines << l }; lines }
check("Zlib::GzipReader#each_line returns the reader", true) { gr.rewind; gr.each_line { |l| l }.equal?(gr) }
check("Zlib::GzipReader#each", ["l1\n", "l2\r\n", "l3\n", "\n", "l4\n", "あい"]) { gr.rewind; lines = []; gr.each { |l| lines << l }; lines }
check("Zlib::GzipReader#each_line without a block", ["l1\n", "l2\r\n"]) { gr.rewind; e = gr.each_line; [e.next, e.next] }
check("Zlib::GzipReader#getbyte", [108, 49, 10]) { gr.rewind; [gr.getbyte, gr.getbyte, gr.getbyte] }
check("Zlib::GzipReader#readbyte", 108) { gr.rewind; gr.readbyte }
check_raises("Zlib::GzipReader#readbyte at the end", EOFError, "end of file reached") { gr.read; gr.readbyte }
check("Zlib::GzipReader#getbyte at the end", nil) { gr.getbyte }
check("Zlib::GzipReader#each_byte", [MAIN.bytesize, 108, nil]) { gr.rewind; bytes = []; r = gr.each_byte { |b| bytes << b }; [bytes.size, bytes[0], r] }
check("Zlib::GzipReader#getc", ["l", "1", "\n"]) { gr.rewind; [gr.getc, gr.getc, gr.getc] }
check("Zlib::GzipReader#getc reads a multibyte character", ["あ", "い", nil]) { gr.rewind; gr.read(MAIN.bytesize - 6); [gr.getc, gr.getc, gr.getc] }
check("Zlib::GzipReader#readchar", ["l", "1"]) { gr.rewind; [gr.readchar, gr.readchar] }
check_raises("Zlib::GzipReader#readchar at the end", EOFError, "end of file reached") { gr.read; gr.readchar }
check("Zlib::GzipReader#each_char", [MAIN.chars.size, "l", "い"]) { gr.rewind; chars = []; gr.each_char { |c| chars << c }; [chars.size, chars[0], chars[-1]] }
check("Zlib::GzipReader#each_char without a block", ["l", "1"]) { gr.rewind; e = gr.each_char; [e.next, e.next] }
check("Zlib::GzipReader#ungetc", ["Z", 0]) { gr.rewind; gr.getc; gr.ungetc("Z"); [gr.getc, gr.pos - 1] }
check("Zlib::GzipReader#ungetc moves the position back", [-1, "ab1"]) { gr.rewind; gr.getc; gr.ungetc("ab"); [gr.pos, gr.read(3)] }
check("Zlib::GzipReader#ungetbyte", ["Al", 0]) { gr.rewind; gr.ungetbyte(0x41); [gr.read(2), gr.pos - 1] }
check("Zlib::GzipReader#readpartial", ["l1\nl", "2\r\nl3\n\nl4\nあい"]) { gr.rewind; [gr.readpartial(4), gr.readpartial(100).force_encoding("UTF-8")] }
check_raises("Zlib::GzipReader#readpartial at the end", EOFError, "end of file reached") { gr.readpartial(1) }
check("Zlib::GzipFile#sync of a reader", [false, true]) { [gr.sync, (gr.sync = true)] }
check("Zlib::GzipFile#to_io of a reader", true) { gr.to_io.is_a?(StringIO) }
src = StringIO.new(unhex(GZ_MAIN))
rd = Zlib::GzipReader.new(src)
check("Zlib::GzipFile#finish of a reader returns the io", [true, true, false]) { [rd.finish.equal?(src), rd.closed?, src.closed?] }
check_raises("Zlib::GzipReader#read after finish", Zlib::GzipFile::Error, "closed gzip stream") { rd.read }
check("Zlib::GzipFile#close of a reader closes the io", [true, true, true]) { r = gz_reader(GZ_ONE); i = r.to_io; [r.close.equal?(i), r.closed?, i.closed?] }
check("Zlib::GzipReader with external_encoding", "ASCII-8BIT") { gz_reader(GZ_MAIN, external_encoding: "ASCII-8BIT").read.encoding.to_s }
check("Zlib::GzipReader#unused with trailing data", ["one", "TAIL"]) do
  r = Zlib::GzipReader.new(StringIO.new(unhex(GZ_ONE) + "TAIL"))
  [r.read, r.unused]
end
check("Zlib::GzipReader.zcat joins members", "onetwo") { Zlib::GzipReader.zcat(StringIO.new(unhex(GZ_ONE) + unhex(GZ_TWO))) }
check("Zlib::GzipReader.zcat yields every member", [nil, ["one", "two"]]) { got = []; r = Zlib::GzipReader.zcat(StringIO.new(unhex(GZ_ONE) + unhex(GZ_TWO))) { |c| got << c }; [r, got] }
check("Zlib::GzipReader reads an empty member", ["", true]) { r = gz_reader(GZ_EMPTY); [r.read, r.eof?] }
check("Zlib::GzipReader reads a PicoRuby written member", TEXT1) { sio = StringIO.new("".b); sw = Zlib::GzipWriter.new(sio); sw.write(TEXT1); sw.close; Zlib::GzipReader.new(StringIO.new(sio.string)).read }
check("Zlib::GzipReader reads a text member", true) { gz_reader(GZ_TEXT).read == words_text(400, 5) }
check("Zlib::GzipReader lines of a text member", true) { gz_reader(GZ_TEXT).readlines == [words_text(400, 5)] }
bad = Zlib::GzipFile::Error.new("x")
check("Zlib::GzipFile::Error#input without input", nil) { bad.input }
check("Zlib::GzipFile::Error#inspect without input", "#<Zlib::GzipFile::Error: x>") { bad.inspect }
check("Zlib::GzipFile::Error#input of a failed reader", ["not gzip", "#<Zlib::GzipFile::Error: not in gzip format, input=\"not gzip\">"]) do
  Zlib::GzipReader.new(StringIO.new("not gzip"))
rescue Zlib::GzipFile::Error => e
  [e.input, e.inspect]
end
check_raises("Zlib::GzipReader.new of an empty io", Zlib::GzipFile::Error, "not in gzip format") { Zlib::GzipReader.new(StringIO.new("")) }
check_raises("Zlib::GzipReader#read of a truncated member", Zlib::GzipFile::Error, "unexpected end of file") { g = unhex(GZ_TEXT); Zlib::GzipReader.new(StringIO.new(g.byteslice(0, 40))).read }
check("Zlib::GzipReader#read of a member with a bad crc returns the data", "one") do
  g = unhex(GZ_ONE)
  g.setbyte(g.bytesize - 5, g.getbyte(g.bytesize - 5) ^ 1)
  Zlib::GzipReader.new(StringIO.new(g)).read
end
check_raises("Zlib::GzipReader#read past a bad crc", Zlib::GzipFile::CRCError, "invalid compressed data -- crc error") do
  g = unhex(GZ_ONE)
  g.setbyte(g.bytesize - 5, g.getbyte(g.bytesize - 5) ^ 1)
  r = Zlib::GzipReader.new(StringIO.new(g))
  r.read
  r.read
end
check_raises("Zlib::GzipReader#readlines past a bad length", Zlib::GzipFile::LengthError, "invalid compressed data -- length error") do
  g = unhex(GZ_ONE)
  g.setbyte(g.bytesize - 1, g.getbyte(g.bytesize - 1) ^ 1)
  Zlib::GzipReader.new(StringIO.new(g)).readlines
end
check_raises("Zlib::GzipReader#unused of a member without a footer", Zlib::GzipFile::NoFooter, "footer is not found") do
  g = unhex(GZ_ONE)
  r = Zlib::GzipReader.new(StringIO.new(g.byteslice(0, g.bytesize - 3)))
  r.read
  r.unused
end

path = File.join(File.dirname(__FILE__), "..", "..", "tmp", "zlib_test_open.gz")
check("Zlib::GzipWriter.open writes a file", ["file data", true]) do
  r = Zlib::GzipWriter.open(path) { |g| g.write("file data"); :done }
  [Zlib.gunzip(File.binread(path)), r == :done]
end
check("Zlib::GzipReader.open reads a file", ["file data", true]) do
  v = Zlib::GzipReader.open(path) { |g| g.read }
  [v, true]
end
File.delete(path)

check_finish
