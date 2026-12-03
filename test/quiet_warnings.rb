# Drops gem-origin Ruby warnings (Rails 4.2 on Ruby 2.7 is ~650 lines a run); ours still show.
# Filtered at warn-time because minitest turns Warning[:deprecated] back on after this loads.
# Off with VERBOSE_WARNINGS=1 or RUBYOPT='-W:deprecated' (CI's 4.2 job sets the latter).
unless ENV['VERBOSE_WARNINGS'] || ENV['RUBYOPT'].to_s.include?('-W:deprecated')
  module QuietGemWarnings
    def warn(message, *args, **kwargs)
      return if message.to_s.include?('/gems/')

      # Forwarding an empty kwargs splat itself warns on Ruby 2.7.
      kwargs.empty? ? super(message, *args) : super
    end
  end

  Warning.extend(QuietGemWarnings)
end
