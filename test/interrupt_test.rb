require "test_helper"
require "timeout"

class InterruptTest < TinyTds::TestCase
  describe "interrupting a query" do
    before { @client = new_connection }

    it "stops promptly on Thread#kill and leaves the connection usable" do
      thread = Thread.new { @client.execute("WAITFOR DELAY '00:00:05'").do }
      sleep 0.2
      elapsed = measure do
        thread.kill
        thread.join
      end

      assert_operator elapsed, :<, 1
      assert_equal [{"one" => 1}], @client.execute("SELECT 1 AS one").to_a
    end

    it "stops promptly on Timeout.timeout and leaves the connection usable" do
      elapsed = measure do
        assert_raises(Timeout::Error) do
          Timeout.timeout(0.3) { @client.execute("WAITFOR DELAY '00:00:05'; SELECT 1 AS one").to_a }
        end
      end

      assert_operator elapsed, :<, 1
      assert_equal [{"one" => 1}], @client.execute("SELECT 1 AS one").to_a
    end
  end

  describe "a signal arriving while the main thread runs a query" do
    before { @client = new_connection }

    it "returns the rows when a trapped signal's handler just returns" do
      handled = 0
      previous = Signal.trap("USR2") { handled += 1 }
      begin
        signal_self_soon("USR2")
        rows = @client.execute("WAITFOR DELAY '00:00:00.500'; SELECT 1 AS one").to_a
      ensure
        Signal.trap("USR2", previous)
      end

      assert_equal 1, handled
      assert_equal [{"one" => 1}], rows
    end

    it "returns the rows when a child process exits" do
      pid = spawn("sleep", "0.15")
      rows = @client.execute("WAITFOR DELAY '00:00:00.500'; SELECT 1 AS one").to_a
      Process.wait(pid)

      assert_equal [{"one" => 1}], rows
    end

    it "returns every result set when the signal arrives after the first is sent" do
      handled = 0
      previous = Signal.trap("USR2") { handled += 1 }
      begin
        signal_self_soon("USR2")
        result = @client.execute(<<~SQL)
          SELECT 1 AS one;
          RAISERROR('flush the first result set', 0, 1) WITH NOWAIT;
          WAITFOR DELAY '00:00:00.500';
          SELECT 2 AS two
        SQL
        sets = result.each
      ensure
        Signal.trap("USR2", previous)
      end

      assert_equal 1, handled
      assert_equal [[{"one" => 1}], [{"two" => 2}]], sets
    end
  end

  private

  def signal_self_soon(signal)
    Thread.new do
      sleep 0.15
      Process.kill(signal, Process.pid)
    end
  end

  def measure
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  end
end
