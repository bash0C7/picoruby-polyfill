require_relative "check"

def enum_case(label, &block)
  observe(label, &block)
end

enum_case("Enumerable#slice_when noblock") { [1].slice_when }
enum_case("Enumerable#slice_when arg") { [1].slice_when(1) { } }
enum_case("Enumerable#slice_before noblock") { [1].slice_before }
enum_case("Enumerable#slice_before both") { [1].slice_before(1) { } }
enum_case("Enumerable#slice_before pattern") { [1, 2, 3, 4].slice_before(Integer).to_a }
enum_case("Enumerable#slice_before pattern eqq") { [1, 2, 3, 4].slice_before(3).to_a }
enum_case("Enumerable#slice_before range pattern") { [1, 2, 3, 4].slice_before(2..3).to_a }
enum_case("Enumerable#slice_after noblock") { [1].slice_after }
enum_case("Enumerable#slice_after both") { [1].slice_after(1) { } }
enum_case("Enumerable#slice_after pattern") { [1, 2, 3, 4].slice_after(2).to_a }
enum_case("Enumerable#slice_after pattern 2") { %w[a b. c d.].slice_after(/\./).to_a }
enum_case("Enumerable#slice_before empty") { [].slice_before { true }.to_a }
enum_case("Enumerable#slice_when empty") { [].slice_when { true }.to_a }
enum_case("Enumerable#slice_after empty") { [].slice_after { true }.to_a }
enum_case("Enumerable#slice_when one") { [1].slice_when { true }.to_a }
enum_case("Enumerable#slice_when class") { [1].slice_when { true }.class }
enum_case("Enumerable#slice_when size") { [1].slice_when { true }.size }
enum_case("Enumerable#slice_when each") { [1, 2].slice_when { |a, b| true }.each { |x| }.class }
enum_case("Enumerable#slice_when next") { e = [1, 2].slice_when { |a, b| true }; [e.next, e.next] }
enum_case("Enumerable#slice_before block with index") { [1, 2, 3].slice_before { |x| x == 2 }.map(&:size) }
enum_case("Enumerable#chain none") { [1].chain.to_a }
enum_case("Enumerable#chain many") { [1].chain([2], [3]).to_a }
enum_case("Enumerator::Chain#inspect") { [1].chain([2]).inspect }
enum_case("Enumerator::Chain#size") { [1].chain([2, 3]).size }
enum_case("Enumerator::Chain#size with an unsized part") { [1].chain(Enumerator.new { |y| y << 1 }).size }
enum_case("Enumerator::Chain#each") { r = []; [1].chain([2]).each { |x| r << x }; r }
enum_case("Enumerator::Chain#each returns itself") { c = [1].chain([2]); c.each { }.equal?(c) }
enum_case("Enumerator::Chain#each without a block") { [1].chain([2]).each.class }
enum_case("Enumerator::Chain superclass") { Enumerator::Chain.superclass }
enum_case("Enumerator#+") { ([1].chain([2]) + [3]).to_a }
enum_case("Enumerator#+ class") { ([1].each + [3]).class }
enum_case("Enumerator#+ inspect") { ([1].each + [3]).inspect }
enum_case("Enumerable#chain map") { [1].chain([2]).map { |x| x * 2 } }
enum_case("Enumerable#chain lazy") { [1].chain([2]).lazy.map { |x| x * 2 }.to_a }
enum_case("Enumerable#chain with_index") { [1].chain([2]).with_index.to_a }
enum_case("Enumerator::Chain.new") { Enumerator::Chain.new([1], [2]).to_a }
enum_case("Enumerable#chain hash") { {a: 1}.chain({b: 2}).to_a }
enum_case("Enumerable#chain multi yield") { o = Object.new; def o.each; yield 1, 2; end; o.extend(Enumerable); o.chain([3]).to_a }
enum_case("Enumerable#compact") { o = Object.new; def o.each; yield 1; yield nil; yield 2; end; o.extend(Enumerable); o.compact }
enum_case("Enumerable#compact range") { (1..3).compact }
enum_case("Enumerable#compact struct") { Struct.new(:a, :b).new(1, nil).compact }
enum_case("Enumerable#compact hash") { {a: nil}.compact }

check_finish
