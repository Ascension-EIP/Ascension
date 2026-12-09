// @date 2026-10-25
// @file failures.dart
// @brief File description.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'package:equatable/equatable.dart';
import 'package:mobile/core/l10n/app_localizations.dart';

/// Base failure class representing domain and data-level errors.
///
/// [message] can be either an i18n translation key (e.g. `'errors.network'`)
/// or a raw message returned by the backend API.
sealed class Failure extends Equatable {
  const Failure(this.message, [this.params = const {}]);

  final String message;
  final Map<String, String> params;

  /// Resolves [message] through [l10n], falling back to the raw string
  /// when [message] is not a translation key.
  String localizedMessage(AppLocalizations l10n) => l10n.tr(message, params);

  @override
  List<Object?> get props => [message, params];
}

/// Failure caused by network/connectivity problems.
final class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'errors.network', super.params]);
}

/// Failure returned by the remote backend API.
final class ServerFailure extends Failure {
  const ServerFailure([super.message = 'errors.server', super.params]);
}

/// Failure related to authentication and session management.
final class AuthFailure extends Failure {
  const AuthFailure([super.message = 'errors.auth', super.params]);
}

/// Failure when reading or writing from local cache or storage.
final class CacheFailure extends Failure {
  const CacheFailure([super.message = 'errors.cache', super.params]);
}

/// Generic unexpected failure.
final class UnexpectedFailure extends Failure {
  const UnexpectedFailure([super.message = 'errors.unexpected', super.params]);
}
