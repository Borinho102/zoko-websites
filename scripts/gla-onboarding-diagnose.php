<?php
/**
 * Diagnostic Google for WooCommerce — étape 1 « Continue » grisé.
 * Exécution : wp eval-file (conteneur transhaul-motors-wp).
 */

if ( ! defined( 'ABSPATH' ) ) {
	exit( 1 );
}

$out = static function ( string $line ): void {
	fwrite( STDOUT, $line . "\n" );
};

$plugin_file = WP_PLUGIN_DIR . '/google-listings-and-ads/google-listings-and-ads.php';
if ( ! file_exists( $plugin_file ) ) {
	$out( 'ERREUR: plugin google-listings-and-ads absent' );
	exit( 1 );
}

$plugin_data = get_file_data(
	$plugin_file,
	array( 'Version' => 'Version' )
);
$out( '=== Google for WooCommerce ' . ( $plugin_data['Version'] ?? '?' ) . ' ===' );
if ( version_compare( (string) ( $plugin_data['Version'] ?? '0' ), '3.12.0', '<' ) ) {
	$out( 'WARN: version < 3.12.0 — bug Continue bouton (mettre à jour le plugin)' );
}

// Adresse WooCommerce (requis pour Continue).
$addr_keys = array(
	'woocommerce_store_address',
	'woocommerce_store_city',
	'woocommerce_default_country',
	'woocommerce_store_postcode',
);
$out( '--- Adresse boutique ---' );
foreach ( $addr_keys as $key ) {
	$val = (string) get_option( $key, '' );
	$out( $key . '=' . ( '' === $val ? '(vide)' : $val ) );
}

// Options GLA (état setup Ads / MC).
$gla_opts = array();
foreach ( wp_load_alloptions() as $name => $value ) {
	if ( 0 === strpos( (string) $name, 'gla_' ) ) {
		$gla_opts[ $name ] = $value;
	}
}
ksort( $gla_opts );
$out( '--- Options gla_* (' . count( $gla_opts ) . ') ---' );
foreach ( $gla_opts as $name => $value ) {
	$preview = is_string( $value ) ? $value : wp_json_encode( $value );
	if ( strlen( $preview ) > 400 ) {
		$preview = substr( $preview, 0, 400 ) . '…';
	}
	$out( $name . ' => ' . $preview );
}

// Jetpack connection token (présence locale).
$jp_opts = array( 'jetpack_options', 'jetpack_private_options' );
$out( '--- WordPress.com / Jetpack ---' );
foreach ( $jp_opts as $name ) {
	$out( $name . ': ' . ( get_option( $name ) ? 'présent' : 'absent' ) );
}

// État setup Google Ads (bloque Continue si une étape est incomplète ou en erreur).
$ads_state = get_option( 'gla_ads_account_state', null );
if ( is_string( $ads_state ) ) {
	$ads_state = maybe_unserialize( $ads_state );
}
$blockers = array();
if ( is_array( $ads_state ) ) {
	$out( '--- gla_ads_account_state (étapes) ---' );
	foreach ( $ads_state as $step => $info ) {
		if ( ! is_array( $info ) ) {
			continue;
		}
		$st  = $info['status'] ?? null;
		$msg = (string) ( $info['message'] ?? '' );
		$out( sprintf( '  %s: status=%s %s', $step, wp_json_encode( $st ), $msg ? "({$msg})" : '' ) );
		// status 1 = OK ; 0 = en attente ; -1 = erreur (ex. token Google révoqué).
		if ( -1 === (int) $st || '-1' === (string) $st ) {
			$blockers[] = "Ads « {$step} » en erreur : {$msg}";
		} elseif ( 0 === (int) $st && in_array( $step, array( 'account_access', 'conversion_action', 'link_merchant', 'billing' ), true ) ) {
			$blockers[] = "Ads « {$step} » pas terminé (status 0)";
		}
	}
	if ( isset( $ads_state['set_id']['status'] ) && 0 === (int) $ads_state['set_id']['status'] ) {
		$blockers[] = 'Bug set_id (GOOWOO-288) → ./scripts/gla-onboarding-repair.sh transhaul repair';
	}
}

$street = (string) get_option( 'woocommerce_store_address', '' );
$city   = (string) get_option( 'woocommerce_store_city', '' );
$postcode = (string) get_option( 'woocommerce_store_postcode', '' );
if ( '' === trim( $street ) || '' === trim( $city ) ) {
	$blockers[] = 'Adresse boutique incomplète (WooCommerce → Réglages → Général)';
}

$billing_url = (string) get_option( 'gla_ads_billing_url', '' );
if ( $billing_url && is_array( $ads_state ) && 0 === (int) ( $ads_state['billing']['status'] ?? 1 ) ) {
	$blockers[] = 'Facturation Google Ads en attente — ouvrir gla_ads_billing_url (admin Google Ads)';
}

$out( '=== BLOQUEURS Continue (étape 1) ===' );
if ( empty( $blockers ) ) {
	$out( '(aucun détecté côté options — vérifier UI + recharger en navigation privée)' );
} else {
	foreach ( $blockers as $i => $line ) {
		$out( ( $i + 1 ) . '. ' . $line );
	}
}
if ( $billing_url ) {
	$out( '--- gla_ads_billing_url ---' );
	$out( $billing_url );
}

$out( '=== Fin diagnostic ===' );