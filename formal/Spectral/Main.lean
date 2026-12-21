import SpectralMtl.Dump

/-- `spectralmtl FILE`: the reference dump of `tests/spectral_dump.c`. -/
def main (args : List String) : IO UInt32 := do
  match args with
  | [path] =>
    IO.print (SpectralMtl.dumpFile (← IO.FS.readFile path))
    return 0
  | _ =>
    IO.eprintln "usage: spectralmtl FILE"
    return 2
