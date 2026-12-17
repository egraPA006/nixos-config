{ config, lib, ... }:
{
  options.pino.music.quantum = lib.mkOption {
    type = lib.types.enum [
      32
      64
      128
      256
      512
      1024
    ];
    default = 128;
    description = "Default PipeWire quantum in samples for music profiles at 48 kHz.";
  };
}
