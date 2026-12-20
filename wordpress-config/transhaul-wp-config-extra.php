<?php
/**
 * Fragment injecté via WORDPRESS_CONFIG_EXTRA (conteneur transhaul-wp uniquement).
 * Proxy HTTPS nginx + ID Google Tag Manager depuis l’environnement Docker.
 */
if ( isset( $_SERVER['HTTP_X_FORWARDED_PROTO'] ) && 'https' === $_SERVER['HTTP_X_FORWARDED_PROTO'] ) {
	$_SERVER['HTTPS'] = 'on';
}
$zoko_gtm = getenv( 'ZOKO_GTM_CONTAINER_ID' );
if ( is_string( $zoko_gtm ) && '' !== trim( $zoko_gtm ) ) {
	define( 'ZOKO_GTM_CONTAINER_ID', trim( $zoko_gtm ) );
}