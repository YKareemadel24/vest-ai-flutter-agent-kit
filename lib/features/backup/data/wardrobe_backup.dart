import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const maxWardrobeBackupBytes = 36 * 1024 * 1024;
const _signature = [0x56, 0x45, 0x53, 0x54, 0x42, 0x4b, 1]; // VESTBK v1
const _saltLength = 16;
final _cipher = AesGcm.with256bits();
final _keyDeriver = Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: 600000,
  bits: 256,
);

Future<Uint8List> encryptWardrobeBackup(
  (Map<String, Object?>, String) input,
) async {
  final (backup, password) = input;
  final plain = utf8.encode(jsonEncode(backup));
  final overhead =
      _signature.length +
      _saltLength +
      _cipher.nonceLength +
      _cipher.macAlgorithm.macLength;
  if (plain.length > maxWardrobeBackupBytes - overhead) {
    throw const FormatException('The wardrobe is too large to back up.');
  }
  final random = Random.secure();
  final salt = List<int>.generate(_saltLength, (_) => random.nextInt(256));
  final key = await _keyDeriver.deriveKeyFromPassword(
    password: password,
    nonce: salt,
  );
  final box = await _cipher.encrypt(plain, secretKey: key, aad: _signature);
  return (BytesBuilder(copy: false)
        ..add(_signature)
        ..add(salt)
        ..add(box.concatenation()))
      .takeBytes();
}

Future<Map<String, Object?>> decryptWardrobeBackup(
  (Uint8List, String) input,
) async {
  final (file, password) = input;
  final saltEnd = _signature.length + _saltLength;
  final overhead =
      saltEnd + _cipher.nonceLength + _cipher.macAlgorithm.macLength;
  if (file.length <= overhead || file.length > maxWardrobeBackupBytes) {
    throw const FormatException('The backup file has an invalid size.');
  }
  for (var index = 0; index < _signature.length; index++) {
    if (file[index] != _signature[index]) {
      throw const FormatException('This backup file format is unsupported.');
    }
  }
  final key = await _keyDeriver.deriveKeyFromPassword(
    password: password,
    nonce: Uint8List.sublistView(file, _signature.length, saltEnd),
  );
  final box = SecretBox.fromConcatenation(
    Uint8List.sublistView(file, saltEnd),
    nonceLength: _cipher.nonceLength,
    macLength: _cipher.macAlgorithm.macLength,
  );
  final List<int> plain;
  try {
    plain = await _cipher.decrypt(box, secretKey: key, aad: _signature);
  } on SecretBoxAuthenticationError {
    throw const FormatException(
      'The password is incorrect or the backup file has changed.',
    );
  }
  final backup = jsonDecode(utf8.decode(plain));
  if (backup is! Map<String, Object?>) {
    throw const FormatException('This backup contains invalid wardrobe data.');
  }
  return backup;
}
