# frozen_string_literal: true

module Dhcp
  module Cookbook
    module TemplateHelpers
      def nil_or_empty?(*values)
        values.any? { |v| v.nil? || (v.respond_to?(:empty?) && v.empty?) }
      end

      def property_array(property)
        return property if property.is_a?(Array)

        [property]
      end

      def property_collection(property)
        property.map do |entry|
          key, value = entry.is_a?(Array) ? entry : entry.split(' ', 2)
          [key.to_s, value.is_a?(Array) ? value.join(', ') : value]
        end
      end

      def property_collection_sorted(property)
        property_collection(property).sort_by(&:first)
      end
    end
  end
end
