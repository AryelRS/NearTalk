// SPDX-License-Identifier: GPL-3.0-or-later

/// Expected outcomes of operations that can fail for reasons outside the
/// program's control (architecture.md §11). Programming errors still throw.
sealed class Result<T> {
  const Result();
}

final class Ok<T> extends Result<T> {
  const Ok(this.value);
  final T value;
}

final class Err<T> extends Result<T> {
  const Err(this.failure);
  final Failure failure;
}

/// System permissions NearTalk may request (docs/threat-model.md §5).
enum AppPermission { microphone, camera, notifications, nearbyDevices }

/// Expected failure categories. Subclasses are added together with the first
/// code that produces them (RULES.md §4), not in advance.
sealed class Failure {
  const Failure();
}

/// No usable local network (Wi-Fi or hotspot).
final class NetworkFailure extends Failure {
  const NetworkFailure();
}

final class PermissionFailure extends Failure {
  const PermissionFailure(this.permission, {this.permanently = false});
  final AppPermission permission;

  /// The user chose "don't ask again"; only system settings can grant it.
  final bool permanently;
}

/// The encrypted local store cannot be read or written (ADR-0016).
/// [permanent] when the data cannot come back (lost Keystore key, tampered or
/// corrupted document): only then may the app offer to start over (T-34).
/// Otherwise (busy Keystore, full disk) retrying may work.
final class StorageFailure extends Failure {
  const StorageFailure({this.permanent = false});
  final bool permanent;
}

/// A scanned code is not a valid NearTalk invitation; [incompatible] when it is
/// one from another protocol version (protocol v1 §4.2).
final class InvalidQrFailure extends Failure {
  const InvalidQrFailure({this.incompatible = false});
  final bool incompatible;
}

/// Anything else that is recoverable by retrying. Never carries payloads or
/// identifiers, so it is always safe to log (architecture.md §12).
final class UnexpectedFailure extends Failure {
  const UnexpectedFailure(this.reason);
  final String reason;
}
