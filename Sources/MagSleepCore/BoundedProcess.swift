        var stdoutBox = Data()
        var stderrBox = Data()
        let queue = DispatchQueue(label: "magsleep.bounded-process")
        queue.async { drain(stdoutPipe, into: &stdoutBox, until: deadline) }
        queue.async { drain(stderrPipe, into: &stderrBox, until: deadline) }
        queue.sync {}
            stdout: stdoutBox,
            stderr: stderrBox,
    private static func drain(_ pipe: Pipe, into data: inout Data, until deadline: Date) {
                data.append(contentsOf: buffer[0..<count])