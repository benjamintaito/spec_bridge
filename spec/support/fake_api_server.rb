# frozen_string_literal: true

require "socket"
require "json"

# A throwaway HTTP server on a local port, so LlmClient is tested through
# the real Net::HTTP code path without any network access.
module FakeApiServer
  # Yields the base URL and a Queue receiving each request as
  # {headers: String, body: String}.
  def with_fake_api(body:, status: 200, delay: 0)
    server = TCPServer.new("127.0.0.1", 0)
    requests = Queue.new
    thread = Thread.new do
      loop do
        socket = server.accept
        headers = +""
        while (line = socket.gets) && line != "\r\n"
          headers << line
        end
        requests << {headers: headers, body: socket.read(headers[/^content-length: (\d+)/i, 1].to_i)}
        sleep delay
        socket.write(
          "HTTP/1.1 #{status} Status\r\nContent-Type: application/json\r\n" \
          "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"
        )
        socket.close
      end
    rescue IOError, SystemCallError
      # server closed
    end

    yield "http://127.0.0.1:#{server.addr[1]}", requests
  ensure
    thread&.kill
    server&.close
  end

  def api_message(*blocks, stop_reason: "end_turn")
    JSON.generate(type: "message", role: "assistant", content: blocks, stop_reason: stop_reason)
  end

  def text_block(text)
    {type: "text", text: text}
  end
end
