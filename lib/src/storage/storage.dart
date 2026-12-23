import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'storage_backend.dart';
import 'supabase_storage.dart';

/// Where files live. Today: Supabase Storage buckets. When an S3-compatible
/// provider is configured, only this factory changes.
class Storage {
  const Storage._();

  static StorageBackend audio([SupabaseClient? client]) =>
      SupabaseStorage(client ?? Supabase.instance.client, AppConfig.audioBucket);

  static StorageBackend covers([SupabaseClient? client]) =>
      SupabaseStorage(client ?? Supabase.instance.client, AppConfig.coversBucket);
}
