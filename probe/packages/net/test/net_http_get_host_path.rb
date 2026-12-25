# Net::HTTP.get_response and Net::HTTP.get take a host, a path and a port as
# well as a URI and its headers.
require "net/http"
require "socket"

server = TCPServer.new("127.0.0.1", 0)
port = server.addr[1]
t = Thread.new do
  4.times do
    c = server.accept
    first = c.gets.to_s.strip
    seen = nil
    while (line = c.gets) && !line.strip.empty?
      seen = line.strip if line.downcase.start_with?("x-a:")
    end
    out = "#{first} #{seen.inspect}"
    c.write("HTTP/1.1 200 OK\r\nContent-Length: #{out.bytesize}\r\nConnection: close\r\n\r\n#{out}")
    c.close
  end
end

res = Net::HTTP.get_response("127.0.0.1", "/a?b=1", port)
p res.class, res.body
p Net::HTTP.get("127.0.0.1", "/c", port)
uri = URI("http://127.0.0.1:#{port}/d")
p Net::HTTP.get_response(uri, { "x-a" => "1" }).body
p Net::HTTP.get(uri)
t.join
server.close
