require "stringio"
require "strscan"
require "pathname"
require "monitor"
require "digest"
require "digest/md5"
require "digest/sha1"
require "digest/sha2"
require "openssl"
require "etc"
require "concurrent/utility/engine"
require "nokogiri"
require "date"
require "bigdecimal"
require "zlib"

dir =File.expand_path(__dir__)

def lines_for(mod, extra_modules: [], private_names: [])
  out = []
  ([mod] + extra_modules).each do |m|
    m.instance_methods(false).each { |n| out << "#{mod.name}##{n}" }
  end
  private_names.each { |n| out << "#{mod.name}##{n}" }
  mod.singleton_methods(false).each { |n| out << "#{mod.name}.#{n}" }
  out
end

lists = {
  "stringio" => lines_for(StringIO, extra_modules: StringIO.ancestors[1, 2]),
  "strscan" => lines_for(StringScanner),
  "pathname" => lines_for(Pathname) + ["Kernel#Pathname"],
  "monitor" => lines_for(Monitor) +
    lines_for(MonitorMixin, private_names: [:mon_initialize, :mon_check_owner]) +
    lines_for(MonitorMixin::ConditionVariable),
  "digest" => lines_for(Digest) + lines_for(Digest::Instance) + lines_for(Digest::Class) +
    lines_for(Digest::Base) + lines_for(Digest::SHA2),
  "openssl" => lines_for(OpenSSL) + lines_for(OpenSSL::Digest) + lines_for(OpenSSL::OpenSSLError) +
    %w[MD4 MD5 RIPEMD160 SHA1 SHA224 SHA256 SHA384 SHA512].flat_map { |n| lines_for(OpenSSL::Digest.const_get(n)) } +
    lines_for(OpenSSL::HMAC) + lines_for(OpenSSL::Cipher) + lines_for(OpenSSL::PKCS5),
  "etc" => lines_for(Etc) + lines_for(Etc::Passwd) + lines_for(Etc::Group),
  "date" => [Date, DateTime].flat_map { |k|
    k.instance_methods(false).reject { |n| k.instance_method(n).source_location }.map { |n| "#{k.name}##{n}" } +
      k.singleton_methods(false).reject { |n| k.method(n).source_location }.map { |n| "#{k.name}.#{n}" }
  } + %w[Time#to_date Time#to_datetime Time#to_time]
}

lists["rubygems"] = lines_for(Gem) + ["Kernel#gem"]

lists["encoding"] = lines_for(Encoding)

lists["nokogiri"] = [Nokogiri, Nokogiri::XML::Node, Nokogiri::XML::Document, Nokogiri::XML::DocumentFragment, Nokogiri::HTML4::Document, Nokogiri::HTML4::DocumentFragment].flat_map { |m| lines_for(m) }

lists["process_system"] = ["Kernel#system"]

lists["concurrent_engine"] = lines_for(Concurrent::Utility::EngineDetector)

lists["bigdecimal"] = (BigDecimal.instance_methods(false).reject { |n| BigDecimal.instance_method(n).source_location }.map { |n| "BigDecimal##{n}" } +
  BigDecimal.singleton_methods(false).reject { |n| BigDecimal.method(n).source_location }.map { |n| "BigDecimal.#{n}" } +
  ["Kernel#BigDecimal"])

lists["zlib"] = lines_for(Zlib) + lines_for(Zlib::ZStream) + lines_for(Zlib::Deflate) + lines_for(Zlib::Inflate) +
  lines_for(Zlib::GzipFile) + lines_for(Zlib::GzipWriter) + lines_for(Zlib::GzipReader) + lines_for(Zlib::GzipFile::Error)

lists.each do |name, lines|
  File.write(File.join(dir, "#{name}_methods.txt"), lines.uniq.sort.join("\n") + "\n")
  puts "#{name}: #{lines.uniq.size}"
end
