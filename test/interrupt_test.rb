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

  private

  def measure
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    yield
    Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
  end
end
