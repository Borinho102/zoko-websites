<?php
/**
 * Plugin Name: Zoko Google Tag Manager
 * Description: Conteneur GTM (head + body) — ID via constante ZOKO_GTM_CONTAINER_ID (docker .env).
 * Version: 1.0.0
 */

if ( ! defined( 'ABSPATH' ) ) {
	exit;
}

/**
 * ID conteneur GTM (ex. GTM-WTHKK84K) défini dans wp-config via WORDPRESS_CONFIG_EXTRA / getenv.
 */
function zoko_gtm_container_id(): string {
	if ( defined( 'ZOKO_GTM_CONTAINER_ID' ) && is_string( ZOKO_GTM_CONTAINER_ID ) ) {
		$id = trim( ZOKO_GTM_CONTAINER_ID );
	} else {
		$id = '';
	}
	/**
	 * Permet surcharge thème / autre mu-plugin sans éditer ce fichier.
	 */
	$id = (string) apply_filters( 'zoko_gtm_container_id', $id );
	if ( ! preg_match( '/^GTM-[A-Z0-9]+$/', $id ) ) {
		return '';
	}
	return $id;
}

/**
 * Snippet GTM standard dans <head> (évite double chargement si déjà présent).
 */
function zoko_gtm_print_head_snippet(): void {
	if ( is_admin() || wp_doing_ajax() || wp_is_json_request() ) {
		return;
	}
	$gtm_id = zoko_gtm_container_id();
	if ( '' === $gtm_id ) {
		return;
	}
	?>
<!-- Google Tag Manager (Zoko) -->
<script>
(function(w,d,s,l,i){w[l]=w[l]||[];w[l].push({'gtm.start':new Date().getTime(),event:'gtm.js'});
var f=d.getElementsByTagName(s)[0],j=d.createElement(s),dl=l!='dataLayer'?'&l='+l:'';j.async=true;
j.src='https://www.googletagmanager.com/gtm.js?id='+i+dl;f.parentNode.insertBefore(j,f);
})(window,document,'script','dataLayer','<?php echo esc_js( $gtm_id ); ?>');
</script>
<!-- End Google Tag Manager -->
	<?php
}
add_action( 'wp_head', 'zoko_gtm_print_head_snippet', 1 );

/**
 * iframe noscript juste après <body> (requis par Google).
 */
function zoko_gtm_print_body_snippet(): void {
	if ( is_admin() || wp_doing_ajax() || wp_is_json_request() ) {
		return;
	}
	$gtm_id = zoko_gtm_container_id();
	if ( '' === $gtm_id ) {
		return;
	}
	?>
<!-- Google Tag Manager (noscript) -->
<noscript><iframe src="https://www.googletagmanager.com/ns.html?id=<?php echo esc_attr( $gtm_id ); ?>"
height="0" width="0" style="display:none;visibility:hidden"></iframe></noscript>
<!-- End Google Tag Manager (noscript) -->
	<?php
}
add_action( 'wp_body_open', 'zoko_gtm_print_body_snippet', 0 );