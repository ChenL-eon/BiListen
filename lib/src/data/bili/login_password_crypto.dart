import 'dart:convert';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart';

import '../../core/error/bili_exception.dart';

/// RSA-1024 在 PKCS#1 v1.5 下的单块最大明文字节数（模长 128 字节 - 11 字节填充开销）。
const int kRsa1024Pkcs1MaxPlainBytes = 117;

/// 借助 Dart 上下文类型推导完成运行时类型检查。
///
/// 这样调用处无需显式书写 `pointycastle` 的类型名，避免 import 未在 pubspec 声明的传递依赖
/// 触发 `depend_on_referenced_packages` lint；非目标子类实例会在此安全抛出并交给上层包装。
T castWithContext<T>(Object value) => value as T;

/// 将 B 站密码加密为表单提交的 base64 密文（API.md 11.3）。
///
/// 规则（源码已核实）：
/// - 拼接顺序：`hash + password`（`hash` 为 `web/key` 返回的 16 字符盐，密码本身不 trim）；
/// - 算法：`encrypt` 包的 `RSA(encoding: RSAEncoding.PKCS1)`（内部为 `PKCS1Encoding(RSAEngine())`，非 OAEP）；
/// - 编码：UTF-8 字节加密后取标准 base64；
/// - 绝不缓存公钥或明文/密文，异常信息中绝不携带密码、hash 或 PEM 内容。
String encryptBiliLoginPassword({
  required String password,
  required String hash,
  required String publicKeyPem,
}) {
  final plain = Uint8List.fromList(utf8.encode('$hash$password'));
  if (plain.isEmpty || hash.isEmpty) {
    throw const BiliApiException(-653, '请输入账号和密码');
  }
  if (plain.length > kRsa1024Pkcs1MaxPlainBytes) {
    throw const BiliApiException(-65501, '密码长度过长，请检查后重试');
  }

  try {
    final parsed = RSAKeyParser().parse(publicKeyPem);
    final encrypter = Encrypter(
      RSA(publicKey: castWithContext(parsed), encoding: RSAEncoding.PKCS1),
    );
    return encrypter.encryptBytes(plain).base64;
  } on BiliApiException {
    rethrow;
  } catch (_) {
    throw const BiliApiException(-65502, '登录公钥解析失败，请稍后重试');
  }
}
