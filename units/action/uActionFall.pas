{$mode objfpc}{$H+}
unit uActionFall;

// Fall action: mascot falls under gravity until reaching the floor.
// Mirrors Java Fall.java.

interface

uses
  Classes, SysUtils,
  uActionBase, uAnimation, uTypes, uMascotBase, uEnvironment;

const
  GRAVITY = 2; // pixels per tick² vertical acceleration

type
  TActionFall = class(TActionBase)
  private
    FCurrentAnimation: TAnimation;
    FVelocityY: Integer;  // current downward velocity
  public
    constructor Create(AAnimations: TAnimationList); reintroduce;
    procedure Init(AMascot: TMascotBase); override;
    procedure Tick; override;
    function IsFinished: Boolean; override;
    function CurrentAnimation: TAnimation; override;
  end;

implementation

constructor TActionFall.Create(AAnimations: TAnimationList);
begin
  inherited Create(AAnimations);
  FCurrentAnimation := nil;
  FVelocityY := 0;
end;

procedure TActionFall.Init(AMascot: TMascotBase);
begin
  inherited Init(AMascot);
  FVelocityY := 0;
  FCurrentAnimation := ChooseAnimation;
end;

procedure TActionFall.Tick;
var
  NewY: Integer;
  Env: TEnvironment;
begin
  if not FStarted then Exit;

  Inc(FTickCount);

  Env := FMascot.Environment;
  if not Assigned(Env) then Exit;

  // Acceleration due to gravity.
  Inc(FVelocityY, GRAVITY);

  // Apply velocity.
  NewY := FMascot.AnchorY + FVelocityY;

  // Clamp to floor (WorkArea.Bottom).
  if NewY >= Env.WorkArea.Bottom then
  begin
    NewY := Env.WorkArea.Bottom;
    FFinished := True;  // landed
  end;

  FMascot.AnchorY := NewY;

  // Animation pose is consumed by TMascot.Apply() via CurrentAnimation/GetPoseAt.
  // The Pose variable is not needed here (gravity overrides DY, DX is ignored).
end;

function TActionFall.IsFinished: Boolean;
begin
  Result := FFinished;
end;

function TActionFall.CurrentAnimation: TAnimation;
begin
  Result := FCurrentAnimation;
end;

end.
