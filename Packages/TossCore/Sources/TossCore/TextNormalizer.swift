import Foundation

/// 読む前に文をそろえる。全角を半角に、ほかの文字体系の数字（١٢٣、१२३、①②）を 0〜9 に。
/// 正規表現の \d はどの文字体系の数字にも当たるが、Int() は 0〜9 しか読めない。そろえておけば落ちない。
public enum TextNormalizer {
    public static func ascii(_ text: String) -> String {
        let half = text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
        guard half.unicodeScalars.contains(where: { !$0.isASCII && $0.properties.numericType == .decimal }) else { return half }
        var out = String.UnicodeScalarView()
        for scalar in half.unicodeScalars {
            if !scalar.isASCII, scalar.properties.numericType == .decimal, let value = scalar.properties.numericValue,
               let ascii = Unicode.Scalar(48 + Int(value)) {
                out.append(ascii)
            } else {
                out.append(scalar)
            }
        }
        return String(out)
    }
}
