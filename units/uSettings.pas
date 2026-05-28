{$mode objfpc}{$H+}
unit uSettings;

// Application settings: loads/saves settings.json using TJSONConfig.

interface

uses
  Classes, SysUtils, jsonconf, uTypes;

type
  TSettings = class
  private
    FConfig:     TJSONConfig;
    FFilePath:   string;
    // Cached values
    FLanguage:         string;
    FAlwaysShowChooser: Boolean;
    FScaling:          Integer;
    FSounds:           Boolean;
    FActiveImageSets:  TStringList; // owned
  public
    constructor Create(const AFilePath: string);
    destructor Destroy; override;

    // Load from file (silently succeeds if file doesn't exist).
    procedure Load;
    // Persist current values to file.
    procedure Save;

    // Active image sets (the mascot character sets to spawn).
    function GetActiveImageSet(AIndex: Integer): string;
    function GetActiveImageSetCount: Integer;
    procedure SetActiveImageSet(AIndex: Integer; const AValue: string);
    procedure AddActiveImageSet(const AValue: string);
    procedure ClearActiveImageSets;

    property Language:          string  read FLanguage  write FLanguage;
    property AlwaysShowChooser: Boolean read FAlwaysShowChooser write FAlwaysShowChooser;
    property Scaling:           Integer read FScaling   write FScaling;
    property Sounds:            Boolean read FSounds    write FSounds;
  end;

implementation

constructor TSettings.Create(const AFilePath: string);
begin
  inherited Create;
  FFilePath := AFilePath;
  FConfig   := TJSONConfig.Create(nil);
  FActiveImageSets := TStringList.Create;

  // Defaults.
  FLanguage          := 'en';
  FAlwaysShowChooser := False;
  FScaling           := 1;
  FSounds            := True;
  FActiveImageSets.Add(DEFAULT_IMAGE_SET);
end;

destructor TSettings.Destroy;
begin
  FActiveImageSets.Free;
  FConfig.Free;
  inherited;
end;

procedure TSettings.Load;
var
  Count: Integer;
  Key:   string;
  Val:   string;
begin
  if not FileExists(FFilePath) then Exit;
  try
    FConfig.Filename := FFilePath;
    // TJSONConfig.GetValue returns UnicodeString; convert explicitly.
    FLanguage          := UTF8Encode(FConfig.GetValue('General/Language', UTF8Decode(FLanguage)));
    FAlwaysShowChooser := FConfig.GetValue('General/AlwaysShowChooser', FAlwaysShowChooser);
    FScaling           := FConfig.GetValue('General/Scaling', FScaling);
    FSounds            := FConfig.GetValue('General/Sounds', FSounds);

    FActiveImageSets.Clear;
    Count := 0;
    repeat
      Key := 'ActiveImageSets/Set' + IntToStr(Count);
      Val := UTF8Encode(FConfig.GetValue(Key, ''));
      if Val <> '' then
      begin
        FActiveImageSets.Add(Val);
        Inc(Count);
      end
      else
        Break;
    until False;

    if FActiveImageSets.Count = 0 then
      FActiveImageSets.Add(DEFAULT_IMAGE_SET);
  except
    // If the file is corrupt, ignore and use defaults.
  end;
end;

procedure TSettings.Save;
var
  I: Integer;
begin
  try
    FConfig.Filename := FFilePath;
    FConfig.SetValue('General/Language', FLanguage);
    FConfig.SetValue('General/AlwaysShowChooser', FAlwaysShowChooser);
    FConfig.SetValue('General/Scaling', FScaling);
    FConfig.SetValue('General/Sounds', FSounds);

    // Remove all existing set keys first (no delete API, so overwrite count+1).
    for I := 0 to FActiveImageSets.Count - 1 do
      FConfig.SetValue('ActiveImageSets/Set' + IntToStr(I), FActiveImageSets[I]);
    // Clear any extra keys from previous saves.
    FConfig.SetValue('ActiveImageSets/Set' + IntToStr(FActiveImageSets.Count), '');

    FConfig.Flush;
  except
    // Best-effort save; ignore errors.
  end;
end;

function TSettings.GetActiveImageSet(AIndex: Integer): string;
begin
  if (AIndex >= 0) and (AIndex < FActiveImageSets.Count) then
    Result := FActiveImageSets[AIndex]
  else
    Result := DEFAULT_IMAGE_SET;
end;

function TSettings.GetActiveImageSetCount: Integer;
begin
  Result := FActiveImageSets.Count;
end;

procedure TSettings.SetActiveImageSet(AIndex: Integer; const AValue: string);
begin
  if (AIndex >= 0) and (AIndex < FActiveImageSets.Count) then
    FActiveImageSets[AIndex] := AValue;
end;

procedure TSettings.AddActiveImageSet(const AValue: string);
begin
  if FActiveImageSets.IndexOf(AValue) < 0 then
    FActiveImageSets.Add(AValue);
end;

procedure TSettings.ClearActiveImageSets;
begin
  FActiveImageSets.Clear;
end;

end.
