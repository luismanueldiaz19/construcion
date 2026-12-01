<?php

use App\Http\Controllers\Api\ReportController;
use App\Http\Controllers\Api\SecurePdfController;
use Barryvdh\DomPDF\Facade\Pdf;
use Illuminate\Support\Facades\Route;

// =========================================================
// GATEWAY CIFRADO PARA TODOS LOS PDFs (SIN EXPONER RUTAS NI IDs)
// =========================================================
Route::get('/d/{token}', [SecurePdfController::class, 'show'])
    ->where('token', '[A-Za-z0-9\-_]+');

// =========================================================
// RUTAS INTERNAS DE PDF (BLOQUEADAS AL ACCESO DIRECTO -> 403)
// =========================================================
Route::middleware('secure.pdf')->group(function () {
    Route::get('/compras/{id}/print', function ($id) {
        $compra = \App\Models\Compra::with('proveedor', 'proyecto', 'detalles.material')->findOrFail($id);
        $pdf = Pdf::loadView('compras.print', compact('compra'));
        return $pdf->stream('factura_compra_' . $id . '.pdf');
    });

    Route::get('/gastos/{id}/print', function ($id) {
        $gasto = \App\Models\GastoProyecto::with(['proyecto', 'subpartida', 'proveedor'])->findOrFail($id);
        $pdf = Pdf::loadView('gastos.print', compact('gasto'));
        return $pdf->stream('comprobante_gasto_' . $id . '.pdf');
    });

    Route::get('/reports/compras/pdf', [ReportController::class, 'comprasPdf']);
    Route::get('/reports/gastos/pdf', [ReportController::class, 'gastosPdf']);
    Route::get('/reports/pagos-cliente/pdf', [ReportController::class, 'pagosClientePdf']);
    Route::get('/reports/estado-resultados/pdf', [ReportController::class, 'estadoResultadosPdf']);
    Route::get('/reports/partida/{id}/pdf', [ReportController::class, 'partidaPdf']);
    Route::get('/reports/proyecto/{id}/pdf', [ReportController::class, 'proyectoPdf']);
});

// =========================================================
// RUTA PARA EL FRONTEND (FLUTTER WEB)
// =========================================================
// Esta ruta atrapa todo lo demás que no sea la API o los PDFs
// y carga la aplicación web de Flutter. Flutter se encarga
// internamente del resto de las rutas en el navegador.
Route::get('/{any}', function () {
    return view('app');
})->where('any', '.*');
