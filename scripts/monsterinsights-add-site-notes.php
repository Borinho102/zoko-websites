<?php
/**
 * Ajoute des Site Notes MonsterInsights — wp eval-file dans le conteneur TransHaul.
 * Utilise monsterinsights_add_site_note(), la classe DB du plugin, ou wp_insert_post (CPT monsterinsights_note).
 */

/**
 * Crée une note via l’API du plugin si disponible.
 *
 * @param array<string, mixed> $row Note (description, date, author_id, important, category_slug).
 * @return int|WP_Error|false ID du post note.
 */
function webistes_mi_create_site_note( array $row ) {
	$description = (string) ( $row['description'] ?? $row['note'] ?? '' );
	if ( '' === $description ) {
		return new WP_Error( 'empty', 'Note vide' );
	}

	$author_id = (int) ( $row['author_id'] ?? 1 );
	$date      = (string) ( $row['date'] ?? current_time( 'mysql' ) );
	$important = ! empty( $row['important'] );
	$category  = (string) ( $row['category_slug'] ?? 'website-updates' );

	// 1. Helper public (Agency / automations).
	if ( function_exists( 'monsterinsights_add_site_note' ) ) {
		$args = array(
			'description' => $description,
			'author_id'   => $author_id,
			'date'        => $date,
			'important'   => $important,
		);
		$term = get_term_by( 'slug', $category, 'monsterinsights_note_category' );
		if ( $term && ! is_wp_error( $term ) ) {
			$args['category_id'] = (int) $term->term_id;
		}
		$result = monsterinsights_add_site_note( $args );
		if ( false !== $result ) {
			return $result;
		}
		$args['note'] = $description;
		unset( $args['description'] );
		$result = monsterinsights_add_site_note( $args );
		if ( false !== $result ) {
			return $result;
		}
	}

	// 2. Classe interne MonsterInsights (même stockage que l’UI Site Notes).
	if ( class_exists( 'MonsterInsights_Site_Notes_DB_Base' ) ) {
		$db = new MonsterInsights_Site_Notes_DB_Base();
		if ( method_exists( $db, 'install' ) ) {
			$db->install();
		}
		$payload = array(
			'note'      => $description,
			'author_id' => $author_id,
			'date'      => $date,
			'category'  => $category,
			'important' => $important,
		);
		if ( method_exists( $db, 'create' ) ) {
			return $db->create( $payload );
		}
	}

	// 3. Fallback CPT — aligné sur MonsterInsights_Site_Notes_DB_Base::create (Lite UI + Plus).
	if ( ! post_type_exists( 'monsterinsights_note' ) ) {
		register_post_type(
			'monsterinsights_note',
			array(
				'public'             => false,
				'publicly_queryable' => false,
				'show_ui'            => false,
				'supports'           => array( 'title', 'author', 'custom-fields' ),
			)
		);
	}

	$post_id = wp_insert_post(
		array(
			'post_title'  => sanitize_text_field( $description ),
			'post_status' => 'publish',
			'post_author' => $author_id,
			'post_date'   => $date,
			'post_type'   => 'monsterinsights_note',
		),
		true
	);

	if ( is_wp_error( $post_id ) ) {
		return $post_id;
	}

	if ( taxonomy_exists( 'monsterinsights_note_category' ) ) {
		wp_set_object_terms( (int) $post_id, $category, 'monsterinsights_note_category' );
	}

	update_post_meta( (int) $post_id, 'important', $important ? 1 : 0 );

	return (int) $post_id;
}

$author_id = 1;
if ( function_exists( 'get_current_user_id' ) && get_current_user_id() > 0 ) {
	$author_id = (int) get_current_user_id();
}

$notes = array(
	array(
		'description'    => 'Infra: phpMyAdmin via admin.transhaulmotors.com + nginx TLS',
		'date'           => '2026-12-20 10:00:00',
		'category_slug'  => 'website-updates',
		'important'      => false,
	),
	array(
		'description'    => 'Infra: Conteneur WordPress TransHaul RAM portée à 2 Go (Docker)',
		'date'           => '2026-12-20 13:00:00',
		'category_slug'  => 'website-updates',
		'important'      => false,
	),
	array(
		'description'    => 'Plugins: MCP Adapter mis à jour (WooCommerce abilities / MCP)',
		'date'           => '2026-12-20 11:30:00',
		'category_slug'  => 'website-updates',
		'important'      => false,
	),
	array(
		'description'    => 'Marketing: Assistant Google Listings & Ads (Merchant Center) — suivi trafic',
		'date'           => '2026-12-20 14:00:00',
		'category_slug'  => 'promotion',
		'important'      => true,
	),
);

$added = 0;
foreach ( $notes as $row ) {
	$row['author_id'] = $author_id;
	$result           = webistes_mi_create_site_note( $row );
	if ( is_wp_error( $result ) ) {
		fwrite( STDERR, 'Échec — ' . $row['description'] . ' : ' . $result->get_error_message() . "\n" );
		continue;
	}
	if ( ! $result ) {
		fwrite( STDERR, 'Échec — ' . $row['description'] . "\n" );
		continue;
	}
	++$added;
	fwrite( STDOUT, "OK (ID {$result}) — {$row['description']}\n" );
}

fwrite( STDOUT, "Site Notes ajoutées : {$added}/" . count( $notes ) . "\n" );
exit( $added > 0 ? 0 : 1 );