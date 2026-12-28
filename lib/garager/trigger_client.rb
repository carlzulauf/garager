class Garager::TriggerClient < OptStruct.new
  option :logger, -> { Logger.new(STDOUT) }
  option :status_interval, 30 # seconds
  attr_reader :control_client, :triggers, :garage, :timer

  init do
    @triggers = Queue.new
    @control_client = Garager::ControlClient.new(triggers: @triggers, logger: logger)
    @garage = Garager::Garage.current(triggers: @triggers, logger: logger)
  end

  def run
    @running = true
    @last_status_at = Time.now - status_interval
    start
    while @running
      name, *params = @triggers.pop(timeout: 1.0)
      if name
        public_send(name, *params)
      else
        update_presumed_state if @last_status_at + status_interval < Time.now
      end
    end
  end

  def update_presumed_state
    status(:presumed_state, garage.presumed)
    @last_status_at = Time.now
  end

  def trigger_stop
    @triggers.push([:stop])
  end

  def status(name, value)
    control_client.update_status(name, value)
  end

  def toggle
    status(:presumed_state, garage.toggle)
  end

  def stop
    @running = false
    control_client&.stop
    @control_thread&.join
  end

  def start
    control_connect
  end

  # Sent by the control client each time it (re)registers with the server
  def registered
    garage.setup
  end

  def air_out
    toggle
    trigger_toggle_in(300)
  end

  def delayed_toggle(minutes_str)
    minutes = minutes_str.to_f
    trigger_toggle_in(minutes * 60) if minutes.positive?
  end

  private

  def trigger_toggle_in(seconds)
    if @timer && @timer.alive?
      info "Unable to schedule toggle. Timer already running."
    else
      info "Triggering toggle in #{seconds} seconds"
      @timer = Thread.new do
        sleep seconds
        @triggers.push([:toggle])
      end
    end
  end

  def control_connect
    return if @control_thread && @control_thread.alive?
    @control_thread = Thread.new { control_client.start }
  end

  def info(msg)
    logger.info "TriggerClient: #{msg}"
  end
end
