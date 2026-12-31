import 'package:flutter/material.dart';
import '../../core/state/smart_soil_scope.dart';
import 'app_theme.dart';

/// Displays explicit cloud sync, authentication, HTTP error (401/403/404/422/502/503),
/// or simulated-mode notices so simulated values are never mistaken for live hardware data.
class BackendStatusBanner extends StatelessWidget {
  final VoidCallback? onRetry;

  const BackendStatusBanner({
    super.key,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final scope = SmartSoilScope.of(context);
    final apiError = scope.backendClient.lastError;
    final errorText = scope.sessionError ??
        scope.dashboard.errorMessage ??
        scope.weather.errorMessage ??
        scope.cropVm.errorMessage ??
        scope.backendClient.readableErrorMessage;

    if (errorText != null && errorText.trim().isNotEmpty) {
      final isAuthExpired = apiError?.isAuthExpired ?? false;
      final isNotFound = apiError?.isNotFound ?? scope.dashboard.hasNoReadingsYet;
      final bg = isNotFound ? Colors.amber.shade50 : Colors.red.shade50;
      final border = isNotFound ? Colors.amber.shade300 : Colors.red.shade200;
      final fg = isNotFound ? Colors.amber.shade900 : AppTheme.statusCritical;

      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: border),
        ),
        child: Row(
          children: [
            Icon(
              isAuthExpired
                  ? Icons.lock_clock_outlined
                  : (isNotFound ? Icons.info_outline : Icons.cloud_off_rounded),
              size: 18,
              color: fg,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                errorText,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ),
            if (isAuthExpired)
              TextButton(
                onPressed: () => scope.onLogout(),
                child: const Text('Sign In'),
              )
            else if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
          ],
        ),
      );
    }

    if (!scope.isLiveBackendMode || scope.dashboard.isSimulated) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.orange.shade50,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.orange.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.science_outlined, size: 16, color: Colors.orange.shade900),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Simulated / Offline telemetry shown — connect Firebase & FastAPI for live field readings.',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.orange.shade900,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return const SizedBox.shrink();
  }
}
