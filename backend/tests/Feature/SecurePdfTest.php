<?php

namespace Tests\Feature;

use App\Models\User;
use App\Services\SecurePdfService;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class SecurePdfTest extends TestCase
{
    use RefreshDatabase;

    public function test_direct_access_to_pdf_routes_is_blocked_with_403(): void
    {
        $this->get('/reports/estado-resultados/pdf?proyecto_id=1')->assertStatus(403);
        $this->get('/reports/proyecto/1/pdf')->assertStatus(403);
        $this->get('/compras/1/print')->assertStatus(403);
        $this->get('/gastos/1/print')->assertStatus(403);
        $this->get('/api/v1/inventario-proyectos/1/pdf')->assertStatus(403);
        $this->get('/api/v1/pagos-historial/Cobro/1/pdf')->assertStatus(403);
        $this->get('/api/v1/ledhouse/estado-resultado/pdf')->assertStatus(403);
    }

    public function test_sign_endpoint_requires_authentication(): void
    {
        $this->postJson('/api/v1/pdf/sign', [
            'url' => '/reports/estado-resultados/pdf?proyecto_id=1',
        ])->assertStatus(401);
    }

    public function test_sign_endpoint_rejects_non_pdf_routes(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $this->postJson('/api/v1/pdf/sign', [
            'url' => '/api/v1/users',
        ])->assertStatus(403);

        $this->postJson('/api/v1/pdf/sign', [
            'url' => '/api/v1/proyectos',
        ])->assertStatus(403);
    }

    public function test_sign_endpoint_generates_opaque_encrypted_url_and_blocks_tampering(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $res = $this->postJson('/api/v1/pdf/sign', [
            'url' => '/reports/estado-resultados/pdf?proyecto_id=1',
        ]);

        $res->assertStatus(200)
            ->assertJsonStructure(['url', 'expires_in']);

        $signedUrl = $res->json('url');
        $this->assertStringContainsString('/d/', $signedUrl);
        $this->assertStringNotContainsString('proyecto_id', $signedUrl);
        $this->assertStringNotContainsString('estado-resultados', $signedUrl);

        // Manipular 1 carácter del token debe devolver 403
        $tamperedUrl = substr($signedUrl, 0, -1) . (str_ends_with($signedUrl, 'A') ? 'B' : 'A');
        $tamperedPath = parse_url($tamperedUrl, PHP_URL_PATH);
        $this->get($tamperedPath)->assertStatus(403);

        // Validar descifrado correcto del token
        $token = ltrim(str_replace('/d/', '', parse_url($signedUrl, PHP_URL_PATH)), '/');
        $service = app(SecurePdfService::class);
        $payload = $service->decryptToken($token);

        $this->assertSame('/reports/estado-resultados/pdf', $payload['path']);
        $this->assertSame(['proyecto_id' => '1'], $payload['query']);
    }

    public function test_encrypted_gateway_dispatches_to_internal_pdf_route(): void
    {
        Sanctum::actingAs(User::factory()->create());

        $res = $this->postJson('/api/v1/pdf/sign', [
            'url' => '/reports/estado-resultados/pdf',
        ])->assertStatus(200);

        $path = parse_url($res->json('url'), PHP_URL_PATH);

        // Al abrir el enlace cifrado, el middleware secure.pdf deja pasar (no 403)
        // y genera el PDF con cabeceras no-store.
        $pdfRes = $this->get($path);
        $this->assertNotEquals(403, $pdfRes->getStatusCode());
        $pdfRes->assertStatus(200);
        $this->assertStringContainsString('application/pdf', (string) $pdfRes->headers->get('Content-Type'));
        $this->assertStringContainsString('no-store', (string) $pdfRes->headers->get('Cache-Control'));
    }
}
