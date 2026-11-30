<?php

namespace Tests\Feature;

use Tests\TestCase;

/** Halaman /privacy publik untuk toko aplikasi (PRIVACY.md). */
class PrivacyPageTest extends TestCase
{
    public function test_privacy_page_is_public_and_bilingual(): void
    {
        config(['visionguard.privacy.contact_email' => '']);

        $this->get('/privacy')->assertOk()
            ->assertSee('Kebijakan Privasi VisionGuard')
            ->assertSee('VisionGuard Privacy Policy')
            ->assertSee('tidak pernah</strong>', false)
            ->assertSee('Hapus akun')
            ->assertSee('Delete account')
            ->assertSee('Midtrans')
            ->assertSee('Google Gemini')
            ->assertSee('kontak pengembang di halaman toko')
            ->assertDontSee('noindex', false);
    }

    public function test_privacy_page_shows_configured_contact(): void
    {
        config(['visionguard.privacy.contact_email' => 'privasi@example.test']);

        $this->get('/privacy')->assertOk()
            ->assertSee('mailto:privasi@example.test', false);
    }
}
