// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'lyrics_cache.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class LyricsCacheAdapter extends TypeAdapter<LyricsCache> {
  @override
  final int typeId = 4;

  @override
  LyricsCache read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return LyricsCache(
      videoId: fields[0] as String,
      trackName: fields[1] as String?,
      artistName: fields[2] as String?,
      plainLyrics: fields[3] as String?,
      notFound: fields[4] as bool,
      cachedAt: fields[5] as DateTime,
      syncedLyrics: fields[6] as String?,
      sourceDurationSec: fields[7] as double?,
      offsetMs: fields[8] == null ? 0 : fields[8] as int,
      schemaVersion: fields[9] == null ? 1 : fields[9] as int,
      autoSyncStatus: fields[10] == null ? 0 : fields[10] as int,
      autoOffsetMs: fields[11] == null ? 0 : fields[11] as int,
    );
  }

  @override
  void write(BinaryWriter writer, LyricsCache obj) {
    writer
      ..writeByte(12)
      ..writeByte(0)
      ..write(obj.videoId)
      ..writeByte(1)
      ..write(obj.trackName)
      ..writeByte(2)
      ..write(obj.artistName)
      ..writeByte(3)
      ..write(obj.plainLyrics)
      ..writeByte(4)
      ..write(obj.notFound)
      ..writeByte(5)
      ..write(obj.cachedAt)
      ..writeByte(6)
      ..write(obj.syncedLyrics)
      ..writeByte(7)
      ..write(obj.sourceDurationSec)
      ..writeByte(8)
      ..write(obj.offsetMs)
      ..writeByte(9)
      ..write(obj.schemaVersion)
      ..writeByte(10)
      ..write(obj.autoSyncStatus)
      ..writeByte(11)
      ..write(obj.autoOffsetMs);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is LyricsCacheAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
