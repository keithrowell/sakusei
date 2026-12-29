# frozen_string_literal: true

require 'date'
require 'set'
require 'fileutils'

require_relative 'vueprint/version'
require_relative 'vueprint/cli'
require_relative 'vueprint/builder'
require_relative 'vueprint/style_pack'
require_relative 'vueprint/file_resolver'
require_relative 'vueprint/erb_processor'
require_relative 'vueprint/md_to_pdf_converter'
require_relative 'vueprint/pdf_concat'
require_relative 'vueprint/multi_file_builder'
require_relative 'vueprint/style_preview'
require_relative 'vueprint/vue_processor'
require_relative 'vueprint/html_converter'
require_relative 'vueprint/page_chrome_translator'

module Vueprint
  class Error < StandardError; end

  # Markdown extensions to auto-discover when a CLI is given a file argument
  # without an extension (e.g. `vueprint-preview ai_workflow_assessment`).
  MARKDOWN_EXTENSIONS = %w[.md .text .markdown].freeze

  # Resolve a file argument by trying known markdown extensions if no extension
  # was given. Returns the input unchanged if the file already exists, is a
  # directory, looks like a glob, or already has an extension.
  def self.resolve_file_extension(file)
    return file if file.nil? || file.empty?
    return file if File.exist?(file)
    return file if File.directory?(file)
    return file if file.include?('*')
    return file if File.extname(file).length.positive?

    MARKDOWN_EXTENSIONS.each do |ext|
      candidate = file + ext
      return candidate if File.exist?(candidate)
    end

    file
  end

  # Main entry point for building PDFs
  def self.build(source_file, options = {})
    Builder.new(source_file, options).build
  end
end
