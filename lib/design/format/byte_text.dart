// DESIGN 4: a file size in decimal units, for example "2.4 MB".
//
// Used for local recovery snapshots (X83). The value is a byte count, never a
// financial value, so a decimal fraction is safe here.
library;

String formatBytes(int bytes) {
  if (bytes < 1000) {
    return '$bytes B';
  }
  if (bytes < 1000 * 1000) {
    return '${(bytes / 1000).toStringAsFixed(1)} KB';
  }
  if (bytes < 1000 * 1000 * 1000) {
    return '${(bytes / (1000 * 1000)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1000 * 1000 * 1000)).toStringAsFixed(1)} GB';
}
