require_relative 'lib/vueprint/version'

Gem::Specification.new do |spec|
  spec.name          = 'vueprint'
  spec.version       = Vueprint::VERSION
  spec.authors       = ['Keith Rowell']
  spec.email         = ['keith@agentaconsulting.com']

  spec.summary       = 'A PDF building system using Markdown, Vue components, ERB and CSS'
  spec.description   = 'Vueprint is a build system for creating PDF documents from Markdown sources with support for ERB templates, VueJS components, and hierarchical styling.'
  spec.homepage      = 'https://github.com/keithrowell/vueprint'
  spec.license       = 'MIT'

  spec.required_ruby_version = '>= 3.0.0'

  spec.files = Dir.chdir(File.expand_path(__dir__)) do
    if File.directory?('.git') && system('git --version', out: File::NULL, err: File::NULL)
      `git ls-files -z`.split("\x0").reject { |f| f.match(%r{\A(?:test|spec|features)/}) }
    else
      # No git (e.g. vendored via `git archive` inside a Docker image) —
      # glob the shipped tree instead.
      Dir.glob('{lib,bin,examples}/**/*', File::FNM_DOTMATCH).select { |f| File.file?(f) } +
        Dir.glob('*').select { |f| File.file?(f) }
    end
  end
  spec.bindir        = 'bin'
  spec.executables   = %w[vueprint vueprint-preview]
  spec.require_paths = ['lib']

  # Dependencies
  spec.add_dependency 'thor', '~> 1.2'
  spec.add_dependency 'erb', '~> 4.0'
  spec.add_dependency 'listen', '~> 3.8'
  spec.add_dependency 'webrick', '~> 1.8'
  # Demoted from a default to a bundled gem in Ruby 3.4, so it is no longer on
  # the load path for free — image_path_resolver.rb requires it.
  spec.add_dependency 'base64', '~> 0.2'

  spec.add_development_dependency 'minitest', '~> 5.0'
  spec.add_development_dependency 'rubocop', '~> 1.0'
end
