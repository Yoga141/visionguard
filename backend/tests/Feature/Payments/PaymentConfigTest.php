<?php

namespace Tests\Feature\Payments;

/** GET /payments/config — label "Mode demo" di halaman Kredit, tanpa membocorkan key. */
class PaymentConfigTest extends PaymentTestCase
{
    public function test_requires_token(): void
    {
        $this->getJson('/api/payments/config')->assertUnauthorized();
    }

    public function test_midtrans_sandbox_is_demo(): void
    {
        $this->useMidtrans();
        $this->loginUser();

        $res = $this->getJson('/api/payments/config')->assertOk()
            ->assertExactJson(['mode' => 'midtrans', 'is_production' => false, 'demo' => true]);

        $this->assertStringNotContainsString(self::DUMMY_SERVER_KEY, $res->getContent());
    }

    public function test_midtrans_production_is_not_demo(): void
    {
        $this->useMidtrans();
        config(['services.midtrans.is_production' => true]);
        $this->loginUser();

        $this->getJson('/api/payments/config')->assertOk()
            ->assertExactJson(['mode' => 'midtrans', 'is_production' => true, 'demo' => false]);
    }

    public function test_simulation_is_always_demo(): void
    {
        config(['visionguard.payment_mode' => 'simulation', 'services.midtrans.is_production' => true]);
        $this->loginUser();

        $this->getJson('/api/payments/config')->assertOk()
            ->assertJsonPath('mode', 'simulation')
            ->assertJsonPath('demo', true);
    }
}
