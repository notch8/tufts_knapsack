# frozen_string_literal: true

module Migration
  # Reads what ProfileCheck checks against: the M3 profile, controlled lists, and Bulkrax's column aliases.
  module ProfileLoading
    BULKRAX_MAPPINGS = 'config/initializers/default_bulkrax_mappings.rb'

    # @param vocabularies_dir [String, nil] lists exported from Dashboard > Controlled vocabularies, as
    #   `<source_key>.csv` or `.yml`; like Hyku, a database list wins over a config file of the same name
    def load(profile_path, authorities_dir, vocabularies_dir = nil, bulkrax_mappings: File.join(ROOT, BULKRAX_MAPPINGS))
      profile = YAML.safe_load_file(profile_path, aliases: true)
      authorities = Dir[File.join(authorities_dir, '*.yml')].to_h { |path| [File.basename(path, '.yml'), yaml_ids(path)] }
      authorities.merge!(exported(vocabularies_dir)) if vocabularies_dir
      new(profile['properties'], authorities, aliases: column_aliases(bulkrax_mappings))
    end

    # Columns Bulkrax reads into a differently named field, such as MIRA's `geog_name` into `geographic_name`.
    def column_aliases(path)
      return {} unless File.exist?(path)

      File.read(path).scan(/'(\w+)' => \{ from: \[([^\]]*)\]([^}]*)\}/).each_with_object({}) do |(field, from, rest), aliases|
        target = rest[/object: '(\w+)'/, 1] || field
        from.scan(/'(\w+)'/).flatten.each { |column| aliases[column] = target unless column == target }
      end
    end

    def exported(dir)
      Dir[File.join(dir, '*.{csv,yml}')].to_h do |path|
        ids = if path.end_with?('.csv')
                Migration.read_csv(path).reject { |row| row['active'].to_s.strip.casecmp?('false') }.map { |row| row['id'] }
              else
                yaml_ids(path)
              end
        [File.basename(path, '.*'), ids]
      end
    end

    def yaml_ids(path)
      Array(YAML.safe_load_file(path)['terms']).reject { |term| term['active'] == false }.map { |term| term['id'] }
    end
  end
end
