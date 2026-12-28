        let server = SocketServer(path: path, queue: queue, onRequest: onRequest)
        XCTAssertNil(readLine(second, timeoutMs: 500), "the server must close after one request")
        XCTAssertNil(readLine(fd, timeoutMs: 2000))