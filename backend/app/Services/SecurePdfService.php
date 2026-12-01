<?php

namespace App\Services;

use Illuminate\Contracts\Encryption\DecryptException;
use Illuminate\Support\Facades\Crypt;
use InvalidArgumentException;

class SecurePdfService
{
    /**
     * Tiempo de vida predeterminado de un enlace cifrado de PDF (en segundos).
     * 15 minutos permite visualizar/imprimir/descargar sin dejar enlaces permanentes expuestos.
     */
    public const DEFAULT_TTL_SECONDS = 900;

    /**
     * Lista blanca estricta de rutas PDF / impresión permitidas para cifrado.
     * Previene que el firmador pueda usarse para exponer endpoints JSON u otras rutas internas.
     */
    private const ALLOWED_PATTERNS = [
        // Rutas web de reportes e impresión
        '#^/compras/\d+/print$#',
        '#^/gastos/\d+/print$#',
        '#^/reports/compras/pdf$#',
        '#^/reports/gastos/pdf$#',
        '#^/reports/pagos-cliente/pdf$#',
        '#^/reports/estado-resultados/pdf$#',
        '#^/reports/partida/\d+/pdf$#',
        '#^/reports/proyecto/\d+/pdf$#',

        // Rutas API v1 de PDFs
        '#^/api/v1/gastos-proyecto/\d+/pdf$#',
        '#^/api/v1/inventario-proyectos/\d+/pdf$#',
        '#^/api/v1/contabilidad/obligaciones/historial/pdf$#',
        '#^/api/v1/contabilidad/conciliaciones/pdf$#',
        '#^/api/v1/compras/\d+/pdf$#',
        '#^/api/v1/pagos-compras/\d+/pdf$#',
        '#^/api/v1/pagos-historial/[A-Za-z0-9_-]+/\d+/pdf$#',
        '#^/api/v1/payrolls/\d+/vouchers/pdf$#',
        '#^/api/v1/ledhouse/estado-resultado/matriz-pdf$#',
        '#^/api/v1/ledhouse/estado-resultado/pdf$#',
        '#^/api/v1/ledhouse/cxc/reporte-general-pdf$#',
        '#^/api/v1/ledhouse/cxc/reporte-agrupado-pdf$#',
        '#^/api/v1/ledhouse/cxc/reporte-pdf/\d+$#',
    ];

    /**
     * Normaliza y valida la ruta/URL solicitada. Devuelve ['path' => string, 'query' => array].
     *
     * @return array{path: string, query: array<string, mixed>}
     */
    public function parseAndValidateUrl(string $rawUrl): array
    {
        $trimmed = trim($rawUrl);
        if ($trimmed === '') {
            throw new InvalidArgumentException('La URL del documento es obligatoria.');
        }

        $parsed = parse_url($trimmed);
        if ($parsed === false || empty($parsed['path'])) {
            throw new InvalidArgumentException('Formato de URL inválido.');
        }

        $path = '/' . ltrim($parsed['path'], '/');
        // Evitar directory traversal o barras duplicadas
        if (str_contains($path, '..') || str_contains($path, '//')) {
            throw new InvalidArgumentException('Ruta de documento inválida.');
        }

        if (!$this->isAllowedPath($path)) {
            throw new InvalidArgumentException('La ruta solicitada no corresponde a un documento PDF autorizado.');
        }

        $query = [];
        if (!empty($parsed['query'])) {
            parse_str($parsed['query'], $query);
        }

        return [
            'path' => $path,
            'query' => $query,
        ];
    }

    public function isAllowedPath(string $path): bool
    {
        foreach (self::ALLOWED_PATTERNS as $pattern) {
            if (preg_match($pattern, $path) === 1) {
                return true;
            }
        }

        return false;
    }

    /**
     * Genera un token cifrado (AES-256-CBC + HMAC-SHA256) codificado en Base64URL.
     */
    public function generateToken(string $rawUrl, ?int $userId = null, int $ttlSeconds = self::DEFAULT_TTL_SECONDS): string
    {
        $validated = $this->parseAndValidateUrl($rawUrl);

        $payload = [
            'p' => $validated['path'],
            'q' => $validated['query'],
            'u' => $userId,
            'e' => now()->timestamp + max(60, min($ttlSeconds, 3600)),
        ];

        $encrypted = Crypt::encryptString(json_encode($payload, JSON_UNESCAPED_SLASHES));

        return rtrim(strtr($encrypted, '+/', '-_'), '=');
    }

    /**
     * Descifra, verifica firma HMAC, expiración y allowlist del token.
     *
     * @return array{path: string, query: array<string, mixed>, user_id: ?int, expires_at: int}
     */
    public function decryptToken(string $token): array
    {
        $token = trim($token);
        if ($token === '' || !preg_match('/^[A-Za-z0-9\-_]+$/', $token)) {
            throw new InvalidArgumentException('Enlace inválido o manipulado.');
        }

        $padded = strtr($token, '-_', '+/');
        $mod = strlen($padded) % 4;
        if ($mod !== 0) {
            $padded .= str_repeat('=', 4 - $mod);
        }

        try {
            $json = Crypt::decryptString($padded);
        } catch (DecryptException $e) {
            throw new InvalidArgumentException('Enlace inválido o manipulado.');
        }

        $data = json_decode($json, true);
        if (!is_array($data) || empty($data['p']) || empty($data['e'])) {
            throw new InvalidArgumentException('Enlace corrupto.');
        }

        if (now()->timestamp > (int) $data['e']) {
            throw new InvalidArgumentException('Este enlace ha expirado. Genere el documento nuevamente desde la aplicación.');
        }

        $path = (string) $data['p'];
        if (!$this->isAllowedPath($path)) {
            throw new InvalidArgumentException('Documento no autorizado.');
        }

        return [
            'path' => $path,
            'query' => is_array($data['q'] ?? null) ? $data['q'] : [],
            'user_id' => isset($data['u']) ? (int) $data['u'] : null,
            'expires_at' => (int) $data['e'],
        ];
    }
}
