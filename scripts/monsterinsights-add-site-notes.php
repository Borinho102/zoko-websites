<?php
/**
 * Ajoute des Site Notes MonsterInsights (GA4 annotations) — exécution : wp eval-file.
 * Nécessite MonsterInsights Pro+ avec Site Notes et monsterinsights_add_site_note().
 */

if ( ! function_exists( 'monsterinsights_add_site_note' ) ) {
	fwrite( STDERR, "monsterinsights_add_site_note() absent — licence Pro+ / Site Notes activé ?\n" );
	exit( 1 );
}

/**
 * Résout la catégorie « Website Updates » (ou première catégorie disponible).
 */
function webistes_mi_note_category_id(): int {
	$tax = 'monsterinsights_note_category';
	foreach ( array( 'website-updates', 'Website Updates' ) as $slug_or_name ) {
		$term = get_term_by( 'slug', $slug_or_name, $tax );
		if ( $term && ! is_wp_error( $term ) ) {
			return (int) $term->term_id;
		}
		$term = get_term_by( 'name', $slug_or_name, $tax );
		if ( $term && ! is_wp_error( $term ) ) {
			return (int) $term->term_id;
		}
	}
	$terms = get_terms( array( 'taxonomy' => $tax, 'hide_empty' => false ) );
	if ( ! is_wp_error( $terms ) && ! empty( $terms ) ) {
		return (int) $terms[0]->term_id;
	}
	return 0;
}

$category_id = webistes_mi_note_category_id();
$author_id   = 1;
if ( function_exists( 'get_current_user_id' ) && get_current_user_id() > 0 ) {
	$author_id = (int) get_current_user_id();
}

// Événements infra / SEO récents TransHaul — ajuster dates si besoin.
$notes = array(
	array(
		'description' => 'Infra: phpMyAdmin via admin.transhaulmotors.com + nginx TLS',
		'date'        => '2026-12-20 10:00:00',
		'important'   => false,
	),
	array(
		'description' => 'Infra: Conteneur WordPress TransHaul RAM portée à 2 Go (Docker)',
		'date'        => '2026-12-20 13:00:00',
		'important'   => false,
	),
	array(
		'description' => 'Plugins: MCP Adapter mis à jour (WooCommerce abilities / MCP)',
		'date'        => '2026-12-20 11:30:00',
		'important'   => false,
	),
	array(
		'description' => 'Marketing: Assistant Google Listings & Ads (Merchant Center) — suivi trafic',
		'date'        => '2026-12-20 14:00:00',
		'important'   => true,
	),
);

$added = 0;
foreach ( $notes as $row ) {
	$args = array(
		'description' => $row['description'],
		'author_id'   => $author_id,
		'date'        => $row['date'],
		'important'   => ! empty( $row['important'] ),
	);
	if ( $category_id > 0 ) {
		$args['category_id'] = $category_id;
	}

	// API publique MonsterInsights : clé description (alias note selon versions).
	$result = monsterinsights_add_site_note( $args );
	if ( false === $result ) {
		$args['note'] = $args['description'];
		unset( $args['description'] );
		$result       = monsterinsights_add_site_note( $args );
	}
	if ( false === $result ) {
		fwrite( STDERR, "Échec note : {$row['description']}\n" );
		continue;
	}
	++$added;
	fwrite( STDOUT, "OK — {$row['description']}\n" );
}

fwrite( STDOUT, "Site Notes ajoutées : {$added}/" . count( $notes ) . " (catégorie ID {$category_id})\n" );
exit( $added > 0 ? 0 : 1 );