import 'package:flutter/material.dart';

import 'app_widgets.dart';
import 'service_startup.dart';

class StartupPage extends StatelessWidget {
  const StartupPage({
    required this.statuses,
    required this.running,
    required this.onRetry,
    super.key,
  });

  final Map<String, ServiceStatus> statuses;
  final bool running;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final servicesReady = statuses.values.every(
      (status) => status.phase == ServicePhase.healthy,
    );
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Panel(
              padding: 30,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [appCyan, appPurple],
                          ),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.blur_on_rounded,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Getting your space ready',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Checking local services before opening your data.',
                              style: TextStyle(color: appMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  for (final service in const [
                    ('backend', 'Backend', Icons.dns_outlined),
                    ('database', 'Database', Icons.storage_outlined),
                    ('ollama', 'Ollama', Icons.auto_awesome_outlined),
                  ])
                    _ServiceRow(
                      label: service.$2,
                      icon: service.$3,
                      status: statuses[service.$1] ??
                          const ServiceStatus(),
                    ),
                  if (running && !servicesReady) ...[
                    const SizedBox(height: 18),
                    const LinearProgressIndicator(),
                  ],
                  if (!running && !servicesReady) ...[
                    const SizedBox(height: 18),
                    const Text(
                      'Personal Space will open after all services are healthy.',
                      style: TextStyle(color: appMuted),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: FilledButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Retry startup'),
                      ),
                    ),
                  ],
                  if (servicesReady) ...[
                    const SizedBox(height: 16),
                    const Row(
                      children: [
                        Icon(Icons.check_circle, color: appGreen, size: 18),
                        SizedBox(width: 9),
                        Text(
                          'All services are ready. Opening your space…',
                          style: TextStyle(color: appGreen),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.label,
    required this.icon,
    required this.status,
  });

  final String label;
  final IconData icon;
  final ServiceStatus status;

  @override
  Widget build(BuildContext context) {
    final healthy = status.phase == ServicePhase.healthy;
    final failed = status.phase == ServicePhase.failed;
    final statusIcon = healthy
        ? Icons.check_circle
        : failed
            ? Icons.error
            : null;
    final color = healthy
        ? appGreen
        : failed
            ? Colors.redAccent
            : appMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          SizedBox(
            width: 95,
            child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          if (statusIcon != null)
            Icon(statusIcon, color: color, size: 18)
          else
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: status.phase == ServicePhase.starting ? appPurple : appMuted,
              ),
            ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              status.detail,
              style: TextStyle(color: failed ? Colors.redAccent : appMuted),
            ),
          ),
        ],
      ),
    );
  }
}
