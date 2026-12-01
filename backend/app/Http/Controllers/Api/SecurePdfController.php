<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Http\Middleware\EnsureSecurePdfAccess;
use App\Services\SecurePdfService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use InvalidArgumentException;
use Symfony\Component\HttpFoundation\Response;

class SecurePdfController extends Controller
{
    public function __construct(
        private readonly SecurePdfService $securePdfService
    ) {}

    /**
     * POST /api/v1/pdf/sign (protegido con auth:sanctum)
     * Genera una URL cifrada y temporal (/d/{token}) sin exponer rutas internas ni IDs de tablas.
     */
    public function sign(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'url' => ['required', 'string', 'max:2000'],
        ]);

        try {
            $token = $this->securePdfService->generateToken(
                $validated['url'],
                $request->user()?->id
            );
        } catch (InvalidArgumentException $e) {
            return response()->json([
                'message' => $e->getMessage(),
            ], 403);
        }

        $baseUrl = rtrim($request->getSchemeAndHttpHost(), '/');
        $signedUrl = $baseUrl . '/d/' . $token;

        return response()->json([
            'url' => $signedUrl,
            'expires_in' => SecurePdfService::DEFAULT_TTL_SECONDS,
        ]);
    }

    /**
     * GET /d/{token}
     * Valida y descifra el token y despacha internamente el documento PDF correspondiente.
     */
    public function show(Request $request, string $token): Response
    {
        try {
            $payload = $this->securePdfService->decryptToken($token);
        } catch (InvalidArgumentException $e) {
            return $this->forbiddenHtml($e->getMessage());
        }

        $internalUri = $payload['path'];
        if (!empty($payload['query'])) {
            $internalUri .= '?' . http_build_query($payload['query']);
        }

        $server = $request->server->all();
        $server['REQUEST_METHOD'] = 'GET';
        $server['REQUEST_URI'] = $internalUri;

        $internalRequest = Request::create(
            $internalUri,
            'GET',
            $payload['query'],
            $request->cookies->all(),
            [],
            $server
        );
        $internalRequest->attributes->set(EnsureSecurePdfAccess::INTERNAL_ATTR, true);

        $originalRequest = app('request');
        try {
            app()->instance('request', $internalRequest);
            $response = app('router')->dispatch($internalRequest);
        } finally {
            app()->instance('request', $originalRequest);
        }

        // Evitar caché en navegadores compartidos
        $response->headers->set('Cache-Control', 'no-store, no-cache, must-revalidate, max-age=0');
        $response->headers->set('Pragma', 'no-cache');
        $response->headers->set('X-Robots-Tag', 'noindex, nofollow');

        return $response;
    }

    private function forbiddenHtml(string $message): Response
    {
        $safeMsg = htmlspecialchars($message, ENT_QUOTES, 'UTF-8');

        return response(
            '<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><title>Enlace no válido</title>'
            . '<style>body{font-family:system-ui,sans-serif;background:#f8fafc;color:#0f172a;display:flex;align-items:center;justify-content:center;min-height:100vh;margin:0}'
            . '.card{background:#fff;border:1px solid #e2e8f0;border-radius:14px;padding:28px 32px;max-width:420px;text-align:center;box-shadow:0 4px 16px rgba(0,0,0,.06)}'
            . 'h1{font-size:18px;margin:0 0 8px;color:#dc2626}p{font-size:13.5px;color:#475569;margin:0;line-height:1.5}</style></head>'
            . '<body><div class="card"><h1>Enlace no autorizado</h1><p>' . $safeMsg . '</p></div></body></html>',
            403,
            ['Content-Type' => 'text/html; charset=UTF-8']
        );
    }
}
