// Copyright 2026 Rohit Dahiya
// SPDX-License-Identifier: Apache-2.0

// Ghidra headless post-script. Produces static function metadata only.
import ghidra.app.script.GhidraScript;
import ghidra.program.model.listing.Function;
import ghidra.program.model.listing.FunctionIterator;
import ghidra.program.model.listing.Instruction;
import ghidra.program.model.listing.InstructionIterator;
import java.io.BufferedWriter;
import java.io.File;
import java.io.FileOutputStream;
import java.io.OutputStreamWriter;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;

public class ExportFunctionInventory extends GhidraScript {
    private String quote(String value) {
        if (value == null) return "null";
        return "\"" + value.replace("\\", "\\\\").replace("\"", "\\\"")
            .replace("\n", "\\n").replace("\r", "\\r") + "\"";
    }

    private String sha256(Function function) throws Exception {
        MessageDigest digest = MessageDigest.getInstance("SHA-256");
        InstructionIterator iterator = currentProgram.getListing().getInstructions(function.getBody(), true);
        while (iterator.hasNext()) {
            Instruction instruction = iterator.next();
            digest.update(instruction.getBytes());
        }
        StringBuilder result = new StringBuilder();
        for (byte b : digest.digest()) result.append(String.format("%02x", b & 0xff));
        return result.toString();
    }

    @Override
    protected void run() throws Exception {
        String[] args = getScriptArgs();
        if (args.length < 1) throw new IllegalArgumentException("Output JSON path is required.");
        File output = new File(args[0]).getCanonicalFile();
        if (output.exists()) throw new IllegalArgumentException("Refusing to overwrite existing function inventory: " + output);
        File parent = output.getParentFile();
        if (parent != null && !parent.isDirectory() && !parent.mkdirs())
            throw new IllegalStateException("Cannot create output directory: " + parent);

        try (BufferedWriter writer = new BufferedWriter(new OutputStreamWriter(
                new FileOutputStream(output), StandardCharsets.UTF_8))) {
            writer.write("{\"schemaVersion\":1,\"program\":" + quote(currentProgram.getName()) + ",\"functions\":[");
            boolean first = true;
            FunctionIterator functions = currentProgram.getFunctionManager().getFunctions(true);
            while (functions.hasNext() && !monitor.isCancelled()) {
                Function function = functions.next();
                long instructionBytes = 0;
                InstructionIterator instructions = currentProgram.getListing().getInstructions(function.getBody(), true);
                while (instructions.hasNext()) instructionBytes += instructions.next().getLength();
                if (!first) writer.write(",");
                first = false;
                writer.write("{\"name\":" + quote(function.getName())
                    + ",\"entryPoint\":" + quote(function.getEntryPoint().toString())
                    + ",\"bodyBytes\":" + instructionBytes
                    + ",\"bodySHA256\":" + quote(sha256(function))
                    + ",\"external\":" + function.isExternal() + "}");
            }
            writer.write("]}");
        }
    }
}
