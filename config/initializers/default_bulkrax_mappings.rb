# frozen_string_literal: true

# OVERRIDE Hyku to replace its default Bulkrax field mappings with one per property in Tufts' m3 profile
#
# Multi-valued fields split on Bulkrax's default separators (colon, semicolon or pipe), except fields whose
# values can hold a colon or semicolon themselves, such as free text, dates with times, URLs, ISBD-style
# values ("Boston : Tufts University") and ids: those split on a pipe only.
pipe = /\s*[|]\s*/

parser_mappings = {
  # Bulkrax's own columns
  'bulkrax_identifier' => { from: ['source_identifier'], source_identifier: true, generated: true, search_field: 'bulkrax_identifier_tesim' },
  'parents' => { from: ['parents'], split: pipe, related_parents_field_mapping: true },
  'children' => { from: ['children'], split: pipe, related_children_field_mapping: true },
  'file' => { from: ['file'], split: pipe },
  'remote_files' => { from: ['remote_files'], split: pipe },

  # Set by the system, never imported
  'arkivo_checksum' => { from: ['arkivo_checksum'], generated: true },
  'date_modified' => { from: ['date_modified'], generated: true },
  'date_uploaded' => { from: ['date_uploaded'], generated: true },
  'depositor' => { from: ['depositor'], generated: true },
  'import_url' => { from: ['import_url'], generated: true },
  'is_child' => { from: ['is_child'], generated: true },
  'label' => { from: ['label'], generated: true },
  'relative_path' => { from: ['relative_path'], generated: true },
  'split_from_pdf_id' => { from: ['split_from_pdf_id'], generated: true },

  # Descriptive
  'abstract' => { from: ['abstract'], split: pipe },
  'access_right' => { from: ['access_right', 'dc_access_rights'], split: pipe },
  'alt_text' => { from: ['alt_text'] },
  'alternative_title' => { from: ['alternative_title'], split: pipe },
  'bibliographic_citation' => { from: ['bibliographic_citation'], split: pipe },
  'contributor' => { from: ['contributor'], split: true },
  'corporate_name' => { from: ['corporate_name'], split: true },
  'creator' => { from: ['creator'], split: true },
  'creator_department' => { from: ['creator_department'], split: true },
  'date_accepted' => { from: ['date_accepted'], split: pipe },
  'date_available' => { from: ['date_available'], split: pipe },
  'date_copyrighted' => { from: ['date_copyrighted'], split: pipe },
  'date_created' => { from: ['date_created'], split: pipe },
  'date_issued' => { from: ['date_issued'], split: pipe },
  'description' => { from: ['description'], split: pipe },
  'extent' => { from: ['extent'], split: pipe },
  'funder' => { from: ['funder'], split: pipe },
  'genre' => { from: ['genre'], split: true },
  'geographic_name' => { from: ['geographic_name', 'geog_name'], split: true },
  'keyword' => { from: ['keyword'], split: true },
  'language' => { from: ['language'], split: true },
  'personal_name' => { from: ['personal_name'], split: true },
  'primary_date' => { from: ['primary_date'], split: pipe },
  'publisher' => { from: ['publisher'], split: pipe },
  'resource_type' => { from: ['resource_type'], split: true },
  'source' => { from: ['source'], split: pipe },
  'steward' => { from: ['steward'] },
  'subject' => { from: ['subject'], split: true },
  'table_of_contents' => { from: ['table_of_contents'], split: pipe },
  'temporal' => { from: ['temporal'], split: true },
  'title' => { from: ['title'], split: pipe },

  # Theses and dissertations
  'advisor' => { from: ['advisor'], split: true },
  'committee_member' => { from: ['committee_member'], split: true },
  'degree_discipline' => { from: ['degree_discipline'], split: true },
  'degree_grantor' => { from: ['degree_grantor'], split: true },
  'degree_level' => { from: ['degree_level'], split: true },
  'degree_name' => { from: ['degree_name'], split: true },

  # Identifiers
  'aspace_cuid' => { from: ['aspace_cuid'] },
  'doi' => { from: ['doi'] },
  'identifier' => { from: ['identifier'], split: pipe },
  'isbn' => { from: ['isbn'], split: true },
  'legacy_pid' => { from: ['legacy_pid'] },
  'oclc' => { from: ['oclc'], split: true },

  # Rights
  'license' => { from: ['license', 'tufts_license'] },
  'rights_holder' => { from: ['rights_holder'], split: pipe },
  'rights_notes' => { from: ['rights_notes', 'rights_note'], split: pipe },
  'rights_statement' => { from: ['rights_statement'] },

  # Relationships kept as text, which may be URLs or titles
  'has_part' => { from: ['has_part'], split: pipe },
  'held_by' => { from: ['held_by'], split: pipe },
  'is_part_of' => { from: ['is_part_of'], split: pipe },
  'is_replaced_by' => { from: ['is_replaced_by'], split: pipe },
  'related_url' => { from: ['related_url'], split: pipe },
  'replaces' => { from: ['replaces'], split: pipe },

  # Staff only
  'accrual_policy' => { from: ['accrual_policy'] },
  'admin_start_date' => { from: ['admin_start_date'], split: pipe },
  'createdby' => { from: ['createdby'], split: true },
  'displays_in' => { from: ['displays_in'], split: true },
  'internal_note' => { from: ['internal_note'], split: pipe },
  'retention_period' => { from: ['retention_period'], split: pipe },

  # Display settings
  'hide_from_catalog_search' => { from: ['hide_from_catalog_search'] },
  'media_viewer' => { from: ['media_viewer'] },
  'show_pdf_download_button' => { from: ['show_pdf_download_button'] },
  'show_pdf_viewer' => { from: ['show_pdf_viewer'] },
  'transcript_ids' => { from: ['transcript_ids'], split: pipe },
  'video_embed' => { from: ['video_embed'] },

  # Redirects: each column fills an entry on the work's redirects
  'path' => { from: ['redirect_path'], object: 'redirects', nested_attributes: true },
  'is_display_url' => { from: ['redirect_is_display_url'], object: 'redirects', nested_attributes: true }
}

Hyku.default_bulkrax_field_mappings = {
  'Bulkrax::BagitParser' => parser_mappings,
  'Bulkrax::CsvParser' => parser_mappings
}
