<?php
/**
 * Réparation étape GLA bloquée : marque set_id comme terminé (GOOWOO-288) + invalide caches options.
 * À utiliser uniquement si Ads + MC sont déjà connectés dans l’UI mais Continue grisé.
 */

if ( ! defined( 'ABSPATH' ) ) {
	exit( 1 );
}

$patch_set_id = static function (): bool {
	$raw = get_option( 'gla_ads_account_state', null );
	if ( null === $raw ) {
		fwrite( STDERR, "gla_ads_account_state absent — pas le scénario set_id\n" );
		return false;
	}
	$state = is_string( $raw ) ? json_decode( $raw, true ) : $raw;
	if ( ! is_array( $state ) ) {
		fwrite( STDERR, "gla_ads_account_state illisible\n" );
		return false;
	}
	if ( ! isset( $state['set_id'] ) || ! is_array( $state['set_id'] ) ) {
		$state['set_id'] = array( 'status' => 1, 'message' => '' );
	} else {
		$state['set_id']['status']  = 1;
		$state['set_id']['message'] = $state['set_id']['message'] ?? '';
	}
	update_option( 'gla_ads_account_state', $state, false );
	wp_cache_delete( 'gla_ads_account_state', 'options' );
	wp_cache_delete( 'alloptions', 'options' );
	fwrite( STDOUT, "OK — set_id status → 1\n" );
	fwrite( STDOUT, wp_json_encode( $state, JSON_PRETTY_PRINT ) . "\n" );
	return true;
};

// Étapes MC souvent attendues (structure variable selon version).
$patch_mc_connected = static function (): void {
	$keys = array( 'gla_merchant_center', 'gla_google_connected', 'gla_setup_complete' );
	foreach ( $keys as $key ) {
		if ( get_option( $key ) !== false ) {
			wp_cache_delete( $key, 'options' );
		}
	}
	fwrite( STDOUT, "Cache options GLA invalidé (recharger setup-mc).\n" );
};

$ok = $patch_set_id();
$patch_mc_connected();
exit( $ok ? 0 : 1 );