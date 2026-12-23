import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'audio_files.dart';
import 'b2_audio.dart';
import 'storage_backend.dart';
import 'supabase_audio.dart';
import 'supabase_storage.dart';

/// Where files live. Recording audio goes through the B2 function; covers stay
/// in Supabase Storage. Only this factory changes when the provider does.
class Storage {
  const Storage._();

  static AudioFiles audio([SupabaseClient? client]) {
    final resolved = client ?? Supabase.instance.client;
    if (AppConfig.audioOnB2 && AppConfig.uploadFunctionUrl.isNotEmpty) {
      return B2AudioFiles(resolved);
    }
    return SupabaseAudioFiles(resolved, AppConfig.audioBucket);
  }

  static StorageBackend covers([SupabaseClient? client]) =>
      SupabaseStorage(client ?? Supabase.instance.client, AppConfig.coversBucket);
}
