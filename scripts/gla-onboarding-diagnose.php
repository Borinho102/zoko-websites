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

// Analyse set_id (bug GOOWOO-288).
$ads_state_raw = get_option( 'gla_ads_account_state', null );
if ( null !== $ads_state_raw ) {
	$ads_state = is_string( $ads_state_raw ) ? json_decode( $ads_state_raw, true ) : $ads_state_raw;
	if ( is_array( $ads_state ) && isset( $ads_state['set_id'] ) ) {
		$status = $ads_state['set_id']['status'] ?? null;
		$out( '--- Ads step set_id status = ' . wp_json_encode( $status ) . ' ---' );
		if ( '0' === (string) $status || 0 === $status || false === $status ) {
			$out( 'REPAIR_CANDIDATE: set_id incomplet → lancer gla-onboarding-repair.sh' );
		}
	}
}

$out( '=== Fin diagnostic ===' );