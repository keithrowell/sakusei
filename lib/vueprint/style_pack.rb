# frozen_string_literal: true

require 'set'
require 'yaml'

module Vueprint
  class StylePack
    STYLE_PACKS_DIR = 'style_packs'
    VUEPRINT_DIR = '.vueprint'
    # The gem was called Sakusei until 0.7. Its folders are still read.
    LEGACY_DIR = '.sakusei'
    CONFIG_DIRS = [VUEPRINT_DIR, LEGACY_DIR].freeze
    VUEPRINT_CONFIG = 'config.yml'

    attr_reader :name, :path, :config, :stylesheet, :header, :footer

    # Path to the base CSS that is always applied before style pack CSS
    def self.base_stylesheet
      File.expand_path('../templates/base.css', __dir__)
    end

    def initialize(path, name = nil)
      @path = path
      @name = name || File.basename(path)
      load_files
    end

    # Discover style pack by walking up the directory tree
    def self.discover(start_dir, requested_name = nil)
      vueprint_path = find_vueprint_dir(start_dir)

      # Resolve name: explicit arg takes priority, then config default
      resolved_name = requested_name
      resolved_name ||= read_config(vueprint_path)['default_style'] if vueprint_path

      if resolved_name
        # Built-in 'default' pack requested explicitly — skip to fallback below
        unless resolved_name == 'default'
          # Search across ALL .vueprint dirs in the tree (not just the nearest),
          # so a named pack in a parent dir is found even if a child .vueprint
          # directory exists but has no style_packs/ subdirectory.
          pack_entry = list_available(start_dir).find { |p| p[:name] == resolved_name }
          raise Error, "Style pack '#{resolved_name}' not found. Run 'vueprint styles' to see available packs." unless pack_entry
          return new(pack_entry[:path], pack_entry[:name])
        end
      else
        # No name at all: use the first pack from the nearest .vueprint
        if vueprint_path
          packs_dir = File.join(vueprint_path, STYLE_PACKS_DIR)
          return load_from_path(packs_dir, nil) if Dir.exist?(packs_dir)
        end
      end

      # Fall back to built-in default style pack
      default_path = File.expand_path('../templates/default_style_pack', __dir__)
      new(default_path, 'default')
    end

    # Set the default style pack in the nearest .vueprint/config.yml
    def self.set_default(start_dir, style_name)
      vueprint_path = find_vueprint_dir(start_dir)
      raise Error, "No .vueprint directory found. Run 'vueprint init' to create a style pack first." unless vueprint_path

      available = list_available(start_dir)
      unless available.any? { |p| p[:name] == style_name }
        raise Error, "Style pack '#{style_name}' not found. Run 'vueprint styles' to see available packs."
      end

      write_config(vueprint_path, 'default_style' => style_name)
    end

    # Initialize a new style pack
    def self.init(directory, name)
      vueprint_path = File.join(directory, VUEPRINT_DIR)
      pack_path = File.join(vueprint_path, STYLE_PACKS_DIR, name)

      FileUtils.mkdir_p(pack_path)

      # Copy default templates
      default_path = File.expand_path('../templates/default_style_pack', __dir__)
      FileUtils.cp_r(Dir.glob("#{default_path}/*"), pack_path)

      pack_path
    end

    def components_dir
      dir = File.join(@path, 'components')
      Dir.exist?(dir) ? dir : nil
    end

    def list_components
      return [] unless components_dir
      Dir.glob(File.join(components_dir, '*.vue')).sort.map do |file|
        {
          name: File.basename(file, '.vue'),
          description: self.class.extract_docs_description(file),
          path: file
        }
      end
    end

    def self.extract_docs_description(file)
      content = File.read(file)
      match = content.match(/<docs>\s*\n\s*(.+)/)
      match ? match[1].strip : nil
    end

    # Find a component by name across style packs and local directories
    def self.find_component(start_dir, component_name)
      # Search in style packs
      vueprint_path = find_vueprint_dir(start_dir)
      if vueprint_path
        packs_dir = File.join(vueprint_path, STYLE_PACKS_DIR)
        if Dir.exist?(packs_dir)
          Dir.glob(File.join(packs_dir, '*')).select { |f| File.directory?(f) }.each do |pack_path|
            component_file = File.join(pack_path, 'components', "#{component_name}.vue")
            if File.exist?(component_file)
              pack = new(pack_path)
              return pack.extract_component_info(component_file)
            end
          end
        end
      end

      # Search in local ./components directory
      local_component = File.join(Dir.pwd, 'components', "#{component_name}.vue")
      if File.exist?(local_component)
        return extract_component_info(local_component, 'local')
      end

      # Search in default style pack
      default_path = File.expand_path('../templates/default_style_pack', __dir__)
      default_component = File.join(default_path, 'components', "#{component_name}.vue")
      if File.exist?(default_component)
        pack = new(default_path, 'default')
        return pack.extract_component_info(default_component)
      end

      nil
    end

    # Extract full component information from a Vue file
    def self.extract_component_info(file, pack_name = nil)
      pack_name ||= File.basename(File.dirname(File.dirname(file)))
      content = File.read(file)

      # Extract docs section
      docs_match = content.match(/<docs>(.+?)<\/docs>/m)
      docs = docs_match ? docs_match[1].strip : nil

      # Extract template section
      template_match = content.match(/<template>(.+?)<\/template>/m)
      template = template_match ? template_match[1].strip : nil

      # Extract script section
      script_match = content.match(/<script(?:\s+setup)?>(.+?)<\/script>/m)
      script = script_match ? script_match[1].strip : nil

      # Extract style section
      style_match = content.match(/<style(?:\s+scoped)?>(.+?)<\/style>/m)
      style = style_match ? style_match[1].strip : nil

      # Parse props from script
      props = parse_props(script) if script

      # Generate usage example
      usage = generate_usage(File.basename(file, '.vue'), props, template)

      {
        name: File.basename(file, '.vue'),
        description: docs ? docs.lines.first&.strip : nil,
        full_description: docs,
        path: file,
        pack_name: pack_name,
        template: template,
        script: script,
        style: style,
        props: props,
        usage: usage
      }
    end

    # Instance method wrapper for extract_component_info
    def extract_component_info(file)
      self.class.extract_component_info(file, @name)
    end

    private_class_method def self.parse_props(script)
      props = []

      # Match defineProps with object syntax
      props_match = script.match(/defineProps\(\{(.+?)\}\)/m)
      if props_match
        props_block = props_match[1]
        # Parse each property
        props_block.scan(/(\w+):\s*\{([^}]+)\}/).each do |name, config|
          prop = { name: name, required: false }
          if config.include?('required: true')
            prop[:required] = true
          elsif config.include?('default:')
            default_match = config.match(/default:\s*([^,\n]+)/)
            prop[:default] = default_match[1].strip if default_match
          end
          if config.include?('type:')
            type_match = config.match(/type:\s*(\w+)/)
            prop[:type] = type_match[1] if type_match
          end
          props << prop
        end
      end

      # Match defineProps with array syntax: defineProps(['name', 'other'])
      array_match = script.match(/defineProps\(\[\s*([^\]]+)\s*\]\)/)
      if array_match
        array_match[1].scan(/['"]([^'"]+)['"]/).each do |name|
          props << { name: name[0], required: true }
        end
      end

      props
    end

    private_class_method def self.generate_usage(name, props, template)
      return "<#{name} />" unless props&.any?

      attrs = props.map do |prop|
        if prop[:required]
          "#{prop[:name]}=\"...\""
        elsif prop[:default]
          "#{prop[:name]}=\"#{prop[:default].gsub(/['"]/, '')}\""
        else
          "#{prop[:name]}=\"...\""
        end
      end

      "<#{name} #{attrs.join(' ')} />"
    end

    # List all available style packs
    def self.list_available(start_dir = '.')
      packs = []
      nearest_vueprint_path = nil

      # Find all .vueprint directories walking up from start_dir
      current = File.expand_path(start_dir)
      visited_dirs = Set.new

      loop do
        CONFIG_DIRS.each do |dir_name|
          vueprint_path = File.join(current, dir_name)
          next unless Dir.exist?(vueprint_path) && visited_dirs.add?(vueprint_path)

          nearest_vueprint_path ||= vueprint_path
          packs_dir = File.join(vueprint_path, STYLE_PACKS_DIR)
          next unless Dir.exist?(packs_dir)

          Dir.glob(File.join(packs_dir, '*')).select { |f| File.directory?(f) }.each do |pack_path|
            packs << { name: File.basename(pack_path), path: pack_path }
          end
        end

        parent = File.dirname(current)
        break if parent == current

        current = parent
      end

      # Add default style pack
      default_path = File.expand_path('../templates/default_style_pack', __dir__)
      packs << { name: 'default', path: default_path }

      # Remove duplicates by name (closer packs take precedence)
      seen_names = Set.new
      unique_packs = packs.select { |p| seen_names.add?(p[:name]) }

      # Mark whichever pack is set as default in config
      default_name = nearest_vueprint_path ? read_config(nearest_vueprint_path)['default_style'] : nil
      unique_packs.map { |p| p.merge(default: p[:name] == default_name) }
    end

    private

    def self.read_config(vueprint_dir)
      config_path = File.join(vueprint_dir, VUEPRINT_CONFIG)
      return {} unless File.exist?(config_path)
      YAML.safe_load(File.read(config_path)) || {}
    rescue Psych::Exception
      {}
    end

    def self.write_config(vueprint_dir, data)
      config_path = File.join(vueprint_dir, VUEPRINT_CONFIG)
      existing = read_config(vueprint_dir)
      File.write(config_path, YAML.dump(existing.merge(data)))
    end

    def self.find_vueprint_dir(start_dir)
      current = File.expand_path(start_dir)

      loop do
        found = CONFIG_DIRS.map { |dir_name| File.join(current, dir_name) }.find { |path| Dir.exist?(path) }
        return found if found

        parent = File.dirname(current)
        break if parent == current # Reached root

        current = parent
      end

      nil
    end

    def self.load_from_path(packs_dir, requested_name)
      available_packs = Dir.glob(File.join(packs_dir, '*')).select { |f| File.directory?(f) }

      raise Error, "No style packs found in #{packs_dir}" if available_packs.empty?

      if requested_name
        pack_path = available_packs.find { |p| File.basename(p) == requested_name }
        raise Error, "Style pack '#{requested_name}' not found" unless pack_path
      elsif available_packs.length == 1
        pack_path = available_packs.first
      else
        # Interactive selection would happen here
        # For now, use the first one
        pack_path = available_packs.first
      end

      new(pack_path)
    end

    def load_files
      @config = find_file('config.js')
      @stylesheet = find_file('style.css')
      @header = find_file('header.html')
      @footer = find_file('footer.html')
    end

    def find_file(name)
      file_path = File.join(@path, name)
      File.exist?(file_path) ? file_path : nil
    end
  end

  class StylePackInitializer
    def initialize(directory, name)
      @directory = directory
      @name = name
    end

    def run
      pack_path = StylePack.init(@directory, @name)
      $stderr.puts "Installing style pack dependencies for '#{@name}'..."
      result = system('npm', 'install', '--prefix', pack_path)
      raise Vueprint::Error, "npm install failed for style pack '#{@name}'. Check #{pack_path}." unless result
      pack_path
    end
  end
end
