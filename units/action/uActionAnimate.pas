{$mode objfpc}{$H+}
unit uActionAnimate;

// Animate action: plays the animation exactly once, then finishes.
// Mirrors Java Animate.java.

interface

uses
  Classes, SysUtils,
  uActionBase, uAnimation, uTypes, uMascotBase;

type
  TActionAnimate = class(TActionBase)
  private
    FCurrentAnimation: TAnimation;
  public
    constructor Create(AAnimations: TAnimationList); reintroduce;
    procedure Init(AMascot: TMascotBase); override;
    procedure Tick; override;
    function IsFinished: Boolean; override;
    function CurrentAnimation: TAnimation; override;
  end;

implementation

constructor TActionAnimate.Create(AAnimations: TAnimationList);
begin
  inherited Create(AAnimations);
  FCurrentAnimation := nil;
end;

procedure TActionAnimate.Init(AMascot: TMascotBase);
begin
  inherited Init(AMascot);
  FCurrentAnimation := ChooseAnimation;
end;

procedure TActionAnimate.Tick;
begin
  if not FStarted then Exit;
  Inc(FTickCount);

  // Finish after the animation's full duration has elapsed.
  if Assigned(FCurrentAnimation) then
  begin
    if FTickCount >= FCurrentAnimation.Duration then
      FFinished := True;
  end
  else
    FFinished := True;
end;

function TActionAnimate.IsFinished: Boolean;
begin
  Result := FFinished;
end;

function TActionAnimate.CurrentAnimation: TAnimation;
begin
  Result := FCurrentAnimation;
end;

end.
