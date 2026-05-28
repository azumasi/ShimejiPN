{$mode objfpc}{$H+}
unit uImagePair;

// Manages sprite images with their left/right mirror pair.
// Images are cached per-key to avoid redundant loading.
// Sprites are stored as TPortableNetworkGraphic to preserve the alpha channel
// needed for per-pixel transparency on both macOS (Cocoa) and Windows (region).

interface

uses
  Classes, SysUtils, Graphics, FPImage, IntfGraphics, LCLType,
  fgl, uTypes;

type
  // A single loaded image with its anchor (foot) coordinate.
  TMascotImage = class
  private
    FPNG:     TPortableNetworkGraphic;
    FAnchorX: Integer;
    FAnchorY: Integer;
  public
    constructor Create(APNG: TPortableNetworkGraphic; AAnchorX, AAnchorY: Integer);
    destructor Destroy; override;
    property PNG:     TPortableNetworkGraphic read FPNG;
    property AnchorX: Integer read FAnchorX;
    property AnchorY: Integer read FAnchorY;
    function Width:  Integer;
    function Height: Integer;
  end;

  // A pair of images: normal (left-facing) and mirrored (right-facing).
  TImagePair = class
  private
    FLeft:  TMascotImage;
    FRight: TMascotImage;
    FKey:   string;
  public
    constructor Create(const APath: string; AAnchorX, AAnchorY: Integer);
    destructor Destroy; override;
    property Left:  TMascotImage read FLeft;
    property Right: TMascotImage read FRight;
    property Key:   string read FKey;
  end;

  // Cache of all loaded TImagePair instances, keyed by "<imageSet>/<path>".
  TImagePairCache = class
  private
    FMap: specialize TFPGMap<string, TImagePair>;
  public
    constructor Create;
    destructor Destroy; override;
    function GetOrLoad(const AImageSet, APath: string; AAnchorX, AAnchorY: Integer): TImagePair;
    function Find(const AKey: string): TImagePair;
    procedure UnloadImageSet(const AImageSet: string);
    procedure Clear;
  end;

// Return a horizontally mirrored copy of the given PNG (alpha preserved).
function MirrorPNG(ASrc: TPortableNetworkGraphic): TPortableNetworkGraphic;

var
  ImageCache: TImagePairCache = nil;

implementation

// ---------------------------------------------------------------------------
// TMascotImage
// ---------------------------------------------------------------------------

constructor TMascotImage.Create(APNG: TPortableNetworkGraphic; AAnchorX, AAnchorY: Integer);
begin
  inherited Create;
  FPNG     := APNG;
  FAnchorX := AAnchorX;
  FAnchorY := AAnchorY;
end;

destructor TMascotImage.Destroy;
begin
  FPNG.Free;
  inherited;
end;

function TMascotImage.Width: Integer;
begin
  Result := FPNG.Width;
end;

function TMascotImage.Height: Integer;
begin
  Result := FPNG.Height;
end;

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

function MirrorPNG(ASrc: TPortableNetworkGraphic): TPortableNetworkGraphic;
var
  SrcIntf, DstIntf: TLazIntfImage;
  W, H, X, Y: Integer;
  C: TFPColor;
begin
  W := ASrc.Width;
  H := ASrc.Height;
  SrcIntf := ASrc.CreateIntfImage;
  try
    DstIntf := TLazIntfImage.Create(0, 0, []);
    try
      DstIntf.DataDescription := SrcIntf.DataDescription;
      DstIntf.SetSize(W, H);
      for Y := 0 to H - 1 do
        for X := 0 to W - 1 do
        begin
          C := SrcIntf.Colors[X, Y];
          DstIntf.Colors[W - 1 - X, Y] := C;
        end;
      Result := TPortableNetworkGraphic.Create;
      Result.LoadFromIntfImage(DstIntf);
    finally
      DstIntf.Free;
    end;
  finally
    SrcIntf.Free;
  end;
end;

// ---------------------------------------------------------------------------
// TImagePair
// ---------------------------------------------------------------------------

constructor TImagePair.Create(const APath: string; AAnchorX, AAnchorY: Integer);
var
  OrigImg, FlipImg: TPortableNetworkGraphic;
  MirrorAnchorX: Integer;
begin
  inherited Create;
  FKey := APath;

  if not FileExists(APath) then
    raise EFileNotFoundException.CreateFmt('Image not found: %s', [APath]);

  OrigImg := TPortableNetworkGraphic.Create;
  OrigImg.LoadFromFile(APath);

  FlipImg := MirrorPNG(OrigImg);

  MirrorAnchorX := OrigImg.Width - AAnchorX;

  FLeft  := TMascotImage.Create(OrigImg, AAnchorX,      AAnchorY);
  FRight := TMascotImage.Create(FlipImg, MirrorAnchorX, AAnchorY);
end;

destructor TImagePair.Destroy;
begin
  FLeft.Free;
  FRight.Free;
  inherited;
end;

// ---------------------------------------------------------------------------
// TImagePairCache
// ---------------------------------------------------------------------------

constructor TImagePairCache.Create;
begin
  inherited Create;
  FMap := specialize TFPGMap<string, TImagePair>.Create;
  FMap.Sorted := True;
end;

destructor TImagePairCache.Destroy;
begin
  Clear;
  FMap.Free;
  inherited;
end;

function TImagePairCache.GetOrLoad(const AImageSet, APath: string; AAnchorX, AAnchorY: Integer): TImagePair;
var
  Key: string;
  Idx: Integer;
  FullPath: string;
begin
  Key := AImageSet + '|' + APath;

  Idx := FMap.IndexOf(Key);
  if Idx >= 0 then
  begin
    Result := FMap.Data[Idx];
    Exit;
  end;

  FullPath := IMG_DIR + PathDelim + AImageSet + PathDelim +
              StringReplace(APath, '/', PathDelim, [rfReplaceAll]);
  if (Length(FullPath) > 0) and (FullPath[1] = PathDelim) then
    Delete(FullPath, 1, 1);

  Result := TImagePair.Create(FullPath, AAnchorX, AAnchorY);
  FMap.Add(Key, Result);
end;

function TImagePairCache.Find(const AKey: string): TImagePair;
var
  Idx: Integer;
begin
  Idx := FMap.IndexOf(AKey);
  if Idx >= 0 then
    Result := FMap.Data[Idx]
  else
    Result := nil;
end;

procedure TImagePairCache.UnloadImageSet(const AImageSet: string);
var
  I: Integer;
  Prefix: string;
begin
  Prefix := AImageSet + '|';
  for I := FMap.Count - 1 downto 0 do
  begin
    if Copy(FMap.Keys[I], 1, Length(Prefix)) = Prefix then
    begin
      FMap.Data[I].Free;
      FMap.Delete(I);
    end;
  end;
end;

procedure TImagePairCache.Clear;
var
  I: Integer;
begin
  for I := 0 to FMap.Count - 1 do
    FMap.Data[I].Free;
  FMap.Clear;
end;

end.
