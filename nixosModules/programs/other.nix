{
  config,
  pkgs,
  pkgsUnstable,
  ...
}: {
  environment.systemPackages = with pkgs; [
    pkgsUnstable.super-productivity
    pkgsUnstable.xournalpp # Xournal++; handwritten note-taking software (alternative to Microsoft OneNote)
    anki-bin # Anki (Spaced Repetition flashcard software); `anki-bin` is more up-to-date than `anki`
    pkgsUnstable.godot
    obs-studio # OBS (screen recording)
    localsend
  ];
}
