// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:neartalk/core/result.dart';

/// What a screen shows (design.md §6). ViewModels expose one of these; views
/// `switch` over it exhaustively, usually through `StateView`.
sealed class UiState<T> {
  const UiState();

  /// Maps an expected failure to the state the user should see.
  factory UiState.fromFailure(Failure failure) => switch (failure) {
    NetworkFailure() => Offline<T>(),
    PermissionFailure(:final permission, :final permanently) =>
      PermissionDenied<T>(permission, permanently: permanently),
    InvalidQrFailure() ||
    StorageFailure() ||
    UnexpectedFailure() => Failed<T>(failure),
  };
}

final class Loading<T> extends UiState<T> {
  const Loading();
}

final class Success<T> extends UiState<T> {
  const Success(this.data);
  final T data;
}

final class Empty<T> extends UiState<T> {
  const Empty();
}

final class Failed<T> extends UiState<T> {
  const Failed(this.failure);
  final Failure failure;
}

/// No usable local network. [data] keeps the last known content, if any.
final class Offline<T> extends UiState<T> {
  const Offline({this.data});
  final T? data;
}

final class PermissionDenied<T> extends UiState<T> {
  const PermissionDenied(this.permission, {this.permanently = false});
  final AppPermission permission;
  final bool permanently;
}

/// Content is available but incomplete (for example, a degraded transport).
final class Partial<T> extends UiState<T> {
  const Partial(this.data, this.issues);
  final T data;
  final List<Failure> issues;
}
