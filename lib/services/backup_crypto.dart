import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:pointycastle/export.dart';

/// Thrown when backup data cannot be decrypted: the password is wrong or the
/// encrypted data is damaged. The two cases cannot be told apart.
class BackupDecryptionException implements Exception {
  const BackupDecryptionException();
}

/// Encrypts and decrypts the contents of CardMinder backup files.
///
/// Current format (`CMBK_V3:`): base64 of salt + nonce + AES-256-GCM output.
/// The key is derived from the password with PBKDF2-HMAC-SHA256.
///
/// Legacy format (`CMBK_V2:`): AES-256-CBC with a fixed IV and a key of
/// SHA-256 over the password and a constant salt. It is only read, never written.
class BackupCrypto {
  static const String currentHeader = 'CMBK_V3:';
  static const String legacyHeader = 'CMBK_V2:';

  static const int pbkdf2Iterations = 100000;
  static const int _saltLength = 16;
  static const int _nonceLength = 12;
  static const int _keyLength = 32;
  static const int _tagBits = 128;

  /// Returns true if [content] starts with a known backup header.
  static bool hasBackupHeader(String content) {
    return content.startsWith(currentHeader) ||
        content.startsWith(legacyHeader);
  }

  /// Encrypts [plainText] with [password] and returns the backup file content.
  static String encrypt(String plainText, String password) {
    final salt = _randomBytes(_saltLength);
    final nonce = _randomBytes(_nonceLength);
    final cipher = _gcmCipher(
      forEncryption: true,
      key: _deriveKey(password, salt),
      nonce: nonce,
    );
    final cipherText = cipher.process(utf8.encode(plainText));
    final body = Uint8List.fromList([...salt, ...nonce, ...cipherText]);
    return '$currentHeader${base64Encode(body)}';
  }

  /// Decrypts backup file [content] with [password] and returns the plain text.
  ///
  /// Throws a [FormatException] if [content] has no known header, and a
  /// [BackupDecryptionException] if the password is wrong or the data is damaged.
  static String decrypt(String content, String password) {
    if (!hasBackupHeader(content)) {
      throw const FormatException('Not a CardMinder backup.');
    }
    try {
      if (content.startsWith(currentHeader)) {
        return _decryptCurrent(
          content.substring(currentHeader.length),
          password,
        );
      }
      return _decryptLegacy(content.substring(legacyHeader.length), password);
    } catch (_) {
      throw const BackupDecryptionException();
    }
  }

  static String _decryptCurrent(String body, String password) {
    final bytes = base64Decode(body);
    if (bytes.length < _saltLength + _nonceLength) {
      throw const FormatException('Backup data is too short.');
    }
    final salt = bytes.sublist(0, _saltLength);
    final nonce = bytes.sublist(_saltLength, _saltLength + _nonceLength);
    final cipherText = bytes.sublist(_saltLength + _nonceLength);
    final cipher = _gcmCipher(
      forEncryption: false,
      key: _deriveKey(password, salt),
      nonce: nonce,
    );
    return utf8.decode(cipher.process(cipherText));
  }

  static String _decryptLegacy(String body, String password) {
    final key = sha256.convert(utf8.encode('$password:CardMinder_Salt_2026!'));
    final iv = utf8.encode('CM_IV_16_BYTES!!');
    final cipher =
        PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))
          ..init(
            false,
            PaddedBlockCipherParameters(
              ParametersWithIV(KeyParameter(Uint8List.fromList(key.bytes)), iv),
              null,
            ),
          );
    final bytes = cipher.process(base64Decode(body));
    // The legacy format has no integrity check, so a wrong password can still
    // "decrypt". Strict UTF-8 plus a JSON object check catches that.
    final text = utf8.decode(bytes);
    if (!text.trimLeft().startsWith('{')) {
      throw const FormatException('Legacy backup did not decrypt to JSON.');
    }
    return text;
  }

  static Uint8List _deriveKey(String password, Uint8List salt) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(salt, pbkdf2Iterations, _keyLength));
    return derivator.process(utf8.encode(password));
  }

  static GCMBlockCipher _gcmCipher({
    required bool forEncryption,
    required Uint8List key,
    required Uint8List nonce,
  }) {
    final params = AEADParameters(
      KeyParameter(key),
      _tagBits,
      nonce,
      Uint8List(0),
    );
    return GCMBlockCipher(AESEngine())..init(forEncryption, params);
  }

  static Uint8List _randomBytes(int length) {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(length, (_) => random.nextInt(256)),
    );
  }
}
