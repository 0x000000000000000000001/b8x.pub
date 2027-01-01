module Inter.Ui.Mod.Input.Type.Query where

data Query a
  = Focus a
  | SetValue String a
