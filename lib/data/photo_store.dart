import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// Takes condition photos with the phone's camera and keeps them in the app's
/// own folder, so they outlive the camera's temporary cache.
class PhotoStore {
  final ImagePicker _picker = ImagePicker();

  /// Returns the stored file's path, or null if the person cancelled or the
  /// phone has no camera.
  Future<String?> take() async {
    try {
      final shot = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (shot == null) return null;
      final dir = Directory(
        '${(await getApplicationDocumentsDirectory()).path}/intake-photos',
      );
      await dir.create(recursive: true);
      final name = 'p-${DateTime.now().microsecondsSinceEpoch}.jpg';
      final kept = await File(shot.path).copy('${dir.path}/$name');
      return kept.path;
    } on Exception {
      return null;
    }
  }

  /// Deletes every stored photo. Used by "delete all data".
  Future<void> deleteAll() async {
    try {
      final dir = Directory(
        '${(await getApplicationDocumentsDirectory()).path}/intake-photos',
      );
      if (await dir.exists()) await dir.delete(recursive: true);
    } on Exception {
      // Nothing to delete, or the folder is already gone.
    }
  }
}
