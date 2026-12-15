# frozen_string_literal: true

module Migration
  # The first works of a batch with everything under them, for trial imports.
  module Slice
    def self.first_works(rows, limit)
      by_id = rows.to_h { |row| [row['source_identifier'], row] }
      root = lambda do |row, seen = []|
        parent = Migration.numbered(row, 'parents').find { |id| by_id.key?(id) && !seen.include?(id) }
        parent && by_id[parent]['model'] != Transform::COLLECTION ? root.call(by_id[parent], seen + [parent]) : row
      end
      roots = rows.reject { |row| row['model'] == Transform::COLLECTION }.map { |row| root.call(row) }.uniq.first(limit)
      rows.select { |row| row['model'] == Transform::COLLECTION || roots.include?(root.call(row)) }
    end
  end
end
