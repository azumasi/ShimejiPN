{$mode objfpc}{$H+}
unit uAnimation;

// Animation data structures: TPose, THotspot, TAnimation.
// Mirrors Java Animation.java / Pose.java / Hotspot.java.

interface

uses
  Classes, SysUtils, fgl, uTypes;

type
  // A single animation frame: which image to display, velocity, and duration.
  TPose = class
  private
    FImageKey: string;  // Cache key for the image pair (e.g. "Shimeji|/shime1.png")
    FDX: Integer;       // Horizontal velocity (pixels per tick)
    FDY: Integer;       // Vertical velocity (pixels per tick)
    FDuration: Integer; // Duration in ticks
    FSoundKey: string;  // Sound key (empty = no sound)
  public
    constructor Create(const AImageKey: string; ADX, ADY, ADuration: Integer;
                       const ASoundKey: string = '');
    property ImageKey: string  read FImageKey;
    property DX:       Integer read FDX;
    property DY:       Integer read FDY;
    property Duration: Integer read FDuration;
    property SoundKey: string  read FSoundKey;
  end;

  TPoseList = specialize TFPGObjectList<TPose>;

  // Hotspot shape enumeration.
  THotspotShape = (hsRectangle, hsEllipse);

  // A clickable region within an animation frame.
  THotspot = class
  private
    FBehaviorName: string;
    FShape:        THotspotShape;
    FX, FY:        Integer; // origin (top-left of bounding box, relative to anchor)
    FW, FH:        Integer; // size
  public
    constructor Create(const ABehaviorName: string; AShape: THotspotShape;
                       AX, AY, AW, AH: Integer);
    function Contains(AX, AY: Integer): Boolean;
    property BehaviorName: string        read FBehaviorName;
    property Shape:        THotspotShape read FShape;
    property X: Integer read FX;
    property Y: Integer read FY;
    property W: Integer read FW;
    property H: Integer read FH;
  end;

  THotspotList = specialize TFPGObjectList<THotspot>;

  // An animation: a list of poses with a total duration and optional condition.
  // GetPoseAt() returns the pose active at the given elapsed-tick position.
  TAnimation = class
  private
    FPoses:     TPoseList;
    FHotspots:  THotspotList;
    FCondition: string;  // Raw JS condition string (or 'true')
    FDuration:  Integer; // Sum of all pose durations
    FIsTurn:    Boolean; // True = plays only when changing direction
  public
    constructor Create(const ACondition: string; AIsTurn: Boolean);
    destructor Destroy; override;
    procedure AddPose(APose: TPose);
    procedure AddHotspot(AHotspot: THotspot);
    // Returns the pose that should be displayed at the given time offset.
    // ATime is modulo-wrapped against FDuration for looping animations.
    function GetPoseAt(ATime: Integer): TPose;
    function HasCondition: Boolean;
    property Poses:     TPoseList    read FPoses;
    property Hotspots:  THotspotList read FHotspots;
    property Condition: string       read FCondition;
    property Duration:  Integer      read FDuration;
    property IsTurn:    Boolean      read FIsTurn;
  end;

  TAnimationList = specialize TFPGObjectList<TAnimation>;

implementation

// ---------------------------------------------------------------------------
// TPose
// ---------------------------------------------------------------------------

constructor TPose.Create(const AImageKey: string; ADX, ADY, ADuration: Integer;
                         const ASoundKey: string);
begin
  inherited Create;
  FImageKey := AImageKey;
  FDX       := ADX;
  FDY       := ADY;
  FDuration := ADuration;
  FSoundKey := ASoundKey;
end;

// ---------------------------------------------------------------------------
// THotspot
// ---------------------------------------------------------------------------

constructor THotspot.Create(const ABehaviorName: string; AShape: THotspotShape;
                            AX, AY, AW, AH: Integer);
begin
  inherited Create;
  FBehaviorName := ABehaviorName;
  FShape        := AShape;
  FX := AX; FY := AY;
  FW := AW; FH := AH;
end;

function THotspot.Contains(AX, AY: Integer): Boolean;
var
  CX, CY, RX, RY: Double;
begin
  if FShape = hsRectangle then
    Result := (AX >= FX) and (AX < FX + FW) and (AY >= FY) and (AY < FY + FH)
  else
  begin
    // Ellipse containment: normalise to unit circle.
    if (FW = 0) or (FH = 0) then
    begin
      Result := False;
      Exit;
    end;
    CX := FX + FW / 2;
    CY := FY + FH / 2;
    RX := (AX - CX) / (FW / 2);
    RY := (AY - CY) / (FH / 2);
    Result := (RX * RX + RY * RY) <= 1.0;
  end;
end;

// ---------------------------------------------------------------------------
// TAnimation
// ---------------------------------------------------------------------------

constructor TAnimation.Create(const ACondition: string; AIsTurn: Boolean);
begin
  inherited Create;
  FCondition := ACondition;
  FIsTurn    := AIsTurn;
  FDuration  := 0;
  FPoses    := TPoseList.Create(True);   // owns objects
  FHotspots := THotspotList.Create(True);
end;

destructor TAnimation.Destroy;
begin
  FPoses.Free;
  FHotspots.Free;
  inherited;
end;

procedure TAnimation.AddPose(APose: TPose);
begin
  FPoses.Add(APose);
  Inc(FDuration, APose.Duration);
end;

procedure TAnimation.AddHotspot(AHotspot: THotspot);
begin
  FHotspots.Add(AHotspot);
end;

function TAnimation.GetPoseAt(ATime: Integer): TPose;
var
  I, Elapsed: Integer;
begin
  Result := nil;
  if FPoses.Count = 0 then
    Exit;
  if FDuration <= 0 then
  begin
    Result := FPoses[0];
    Exit;
  end;

  // Wrap time to animation duration for looping.
  Elapsed := ATime mod FDuration;

  for I := 0 to FPoses.Count - 1 do
  begin
    Dec(Elapsed, FPoses[I].Duration);
    if Elapsed < 0 then
    begin
      Result := FPoses[I];
      Exit;
    end;
  end;

  // Fallback: return last pose.
  Result := FPoses[FPoses.Count - 1];
end;

function TAnimation.HasCondition: Boolean;
begin
  Result := (FCondition <> '') and (FCondition <> 'true');
end;

end.
