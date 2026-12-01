import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/constants.dart';
import '../widgets/app_alert.dart';
import 'http_service.dart';

/// Servicio centralizado para abrir cualquier documento PDF a través de una URL
/// cifrada temporal (`/d/<token>`) firmada por el backend Laravel.
///
/// Evita exponer rutas internas, nombres de tablas o IDs en el navegador (IDOR).
class PdfLauncherService {
  static final HttpService _http = HttpService();

  /// Extrae la ruta relativa (path + query) a partir de una URL completa o relativa.
  static String _extractRelativePath(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final parsed = Uri.parse(trimmed);
      final path = parsed.path;
      return parsed.hasQuery ? '$path?${parsed.query}' : path;
    }
    if (trimmed.startsWith(host)) {
      return trimmed.substring(host.length);
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  /// Solicita al backend una URL cifrada temporal (`/d/<token>`) para el PDF.
  static Future<Uri> getSignedPdfUri(String rawPdfUrl) async {
    final relativePath = _extractRelativePath(rawPdfUrl);
    final response = await _http.post('pdf/sign', {'url': relativePath});

    if (response is Map && response['url'] != null) {
      return Uri.parse(response['url'].toString());
    }

    throw Exception('El servidor no devolvió una URL cifrada válida.');
  }

  /// Determina si la URL apunta a un endpoint PDF/impresión protegido por el backend.
  static bool isProtectedPdfUrl(String rawUrl) {
    final relative = _extractRelativePath(rawUrl);
    final path = Uri.parse(relative).path;
    return path.endsWith('/pdf') ||
        path.endsWith('/print') ||
        path.endsWith('-pdf') ||
        path.contains('/cxc/reporte-pdf/');
  }

  /// Abre una URL: si corresponde a un PDF/impresión protegido, la cifra primero
  /// mediante `/api/v1/pdf/sign`; de lo contrario (ej. imagen subida), la abre directamente.
  static Future<bool> openSmartUrl(
    BuildContext context,
    String rawUrl, {
    String errorMessage = 'No se pudo abrir el documento.',
    LaunchMode mode = LaunchMode.platformDefault,
  }) async {
    if (isProtectedPdfUrl(rawUrl)) {
      return openPdf(
        context,
        rawUrl,
        errorMessage: errorMessage,
        mode: mode,
      );
    }

    final uri = Uri.parse(rawUrl);
    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri, mode: mode);
    }
    if (context.mounted) {
      AppAlert.showToast(context, errorMessage, type: AppAlertType.error);
    }
    return false;
  }

  /// Firma y abre el PDF en el navegador/visor externo.
  static Future<bool> openPdf(
    BuildContext context,
    String rawPdfUrl, {
    String errorMessage = 'No se pudo abrir el documento PDF.',
    LaunchMode mode = LaunchMode.platformDefault,
  }) async {
    try {
      final signedUri = await getSignedPdfUri(rawPdfUrl);
      if (await canLaunchUrl(signedUri)) {
        return await launchUrl(signedUri, mode: mode);
      }
      if (context.mounted) {
        AppAlert.showToast(context, errorMessage, type: AppAlertType.error);
      }
      return false;
    } catch (e) {
      if (context.mounted) {
        final msg = e.toString().replaceAll('Exception: ', '').trim();
        AppAlert.showToast(
          context,
          msg.isEmpty ? errorMessage : msg,
          type: AppAlertType.error,
        );
      }
      return false;
    }
  }
}
