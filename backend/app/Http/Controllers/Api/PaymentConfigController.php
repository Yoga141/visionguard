<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Services\Payments\PaymentManager;
use Illuminate\Http\JsonResponse;

/**
 * GET /payments/config — mode pembayaran untuk label "Mode demo" di halaman
 * Kredit (S-09). Hanya mode & flag lingkungan, **tidak pernah** nilai key.
 */
class PaymentConfigController extends Controller
{
    public function __invoke(PaymentManager $payments): JsonResponse
    {
        $mode = $payments->mode();
        $isProduction = (bool) config('services.midtrans.is_production');

        return response()->json([
            'mode' => $mode,
            'is_production' => $isProduction,
            // Tidak ada uang sungguhan: Midtrans Sandbox atau halaman bayar simulasi.
            'demo' => $mode === PaymentManager::MODE_SIMULATION || ! $isProduction,
        ]);
    }
}
