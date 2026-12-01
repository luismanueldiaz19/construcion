<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Bloquea el acceso directo desde el navegador a rutas de generación de PDF
 * que expongan IDs en texto plano (prevención de IDOR).
 *
 * Solo permite pasar cuando el request fue despachado internamente por
 * `SecurePdfController` tras descifrar y validar un token AES-256 + HMAC vigente.
 */
class EnsureSecurePdfAccess
{
    public const INTERNAL_ATTR = '_secure_pdf_verified';

    public function handle(Request $request, Closure $next): Response
    {
        if ($request->attributes->get(self::INTERNAL_ATTR) === true) {
            return $next($request);
        }

        if ($request->expectsJson()) {
            return response()->json([
                'message' => 'Acceso directo denegado. Debe utilizar un enlace cifrado válido.',
            ], 403);
        }

        return response(
            '<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><title>Acceso Denegado</title>'
            . '<style>body{font-family:system-ui,sans-serif;background:#f8fafc;color:#0f172a;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0}'
            . '.card{background:#fff;border:1px solid #e2e8f0;border-radius:14px;padding:28px 32px;max-width:420px;text-align:center;box-shadow:0 4px 16px rgba(0,0,0,.06)}'
            . 'h1{font-size:18px;margin:0 0 8px;color:#dc2626}p{font-size:13.5px;color:#475569;margin:0;line-height:1.5}</style></head>'
            . '<body><div class="card"><h1>Acceso Denegado (403)</h1>'
            . '<p>El acceso directo a este documento está restringido por seguridad. Ábralo desde la aplicación para generar un enlace cifrado temporal.</p>'
            . '</div></body></html>',
            403,
            ['Content-Type' => 'text/html; charset=UTF-8']
        );
    }
}
