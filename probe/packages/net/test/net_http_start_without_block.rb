# Net::HTTP.start without a block answers the started session, which stays
# open until finish. With one, the session lasts for the block.
require "net/http"
require "socket"

server = TCPServer.new("127.0.0.1", 0)
port = server.addr[1]
t = Thread.new do
  2.times do
    c = server.accept
    while (line = c.gets) && !line.strip.empty?
    end
    c.write("HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nhi")
    c.close
  end
end

http = Net::HTTP.start("127.0.0.1", port, open_timeout: 5)
p http.class, http.started?
p http.get("/").body
http.finish
p http.started?

p Net::HTTP.start("127.0.0.1", port) { |h| h.get("/").body }
t.join
server.close
