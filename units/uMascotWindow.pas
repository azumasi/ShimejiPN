{$mode objfpc}{$H+}
{$IFDEF DARWIN}
{$modeswitch objectivec1}
{$ENDIF}
unit uMascotWindow;

// Abstract mascot window interface + macOS development implementation.
// Each TMascot owns one TMascotWindow for rendering.
// Mac dev: frameless always-on-top TForm with a TImage component.
// Transparency is achieved via Cocoa ObjC bridge (NSWindow/NSView clearColor)
// plus TImage.Transparent which respects the PNG alpha channel.

interface

uses
  Classes, SysUtils, Forms, Graphics, Controls, ExtCtrls;

type
  // Abstract base: platform-independent window interface.
  TMascotWindow = class abstract
  protected
    FLeft, FTop, FWidth, FHeight: Integer;
  public
    constructor Create; virtual;
    destructor Destroy; override;
    // Set the image (PNG) to display. PNG alpha channel is used for transparency.
    procedure SetImage(APNG: TPortableNetworkGraphic; AWidth, AHeight: Integer); virtual; abstract;
    // Move the window so the top-left corner is at AScreenX, AScreenY.
    procedure SetPosition(AScreenX, AScreenY: Integer); virtual; abstract;
    procedure Show; virtual; abstract;
    procedure Hide; virtual; abstract;
    procedure Dispose; virtual; abstract;
    property Left:   Integer read FLeft;
    property Top:    Integer read FTop;
    property Width:  Integer read FWidth;
    property Height: Integer read FHeight;
  end;

  // macOS development window: frameless always-on-top TForm with TImage.
  // Transparency is achieved via the Cocoa ObjC bridge (NSWindow/NSView clearColor)
  // and TImage.Transparent which enables per-pixel alpha from the PNG bitmap.
  TMacMascotWindow = class(TMascotWindow)
  private
    FForm:                TForm;
    FImgControl:          TImage;
    FTransparencyApplied: Boolean;
    procedure ApplyTransparency;
  public
    constructor Create; override;
    destructor Destroy; override;
    procedure SetImage(APNG: TPortableNetworkGraphic; AWidth, AHeight: Integer); override;
    procedure SetPosition(AScreenX, AScreenY: Integer); override;
    procedure Show; override;
    procedure Hide; override;
    procedure Dispose; override;
  end;

implementation

{$IFDEF DARWIN}
uses CocoaAll;

type
  // TCocoaWindowContent (NSView subclass) exposes setBackgroundColor: but NSView
  // does not declare it, so we extend the external class to send the message.
  NSViewWithBGColor = objcclass external (NSView)
    procedure setBackgroundColor(aColor: NSColor); message 'setBackgroundColor:';
  end;
{$ENDIF}

// ---------------------------------------------------------------------------
// TMascotWindow
// ---------------------------------------------------------------------------

constructor TMascotWindow.Create;
begin
  inherited Create;
  FLeft   := -9999;
  FTop    := -9999;
  FWidth  := 1;
  FHeight := 1;
end;

destructor TMascotWindow.Destroy;
begin
  inherited;
end;

// ---------------------------------------------------------------------------
// TMacMascotWindow
// ---------------------------------------------------------------------------

constructor TMacMascotWindow.Create;
begin
  inherited Create;
  FTransparencyApplied := False;

  FForm := TForm.CreateNew(nil);
  FForm.BorderStyle   := bsNone;
  FForm.FormStyle     := fsStayOnTop;
  FForm.ShowInTaskBar := stNever;
  FForm.Left          := -9999;
  FForm.Top           := -9999;
  FForm.Width         := 128;
  FForm.Height        := 128;

  FImgControl := TImage.Create(FForm);
  FImgControl.Parent      := FForm;
  FImgControl.Left        := 0;
  FImgControl.Top         := 0;
  FImgControl.Width       := 128;
  FImgControl.Height      := 128;
  FImgControl.Stretch     := False;
  FImgControl.Transparent := True;
end;

destructor TMacMascotWindow.Destroy;
begin
  if Assigned(FForm) then
    FreeAndNil(FForm);
  inherited;
end;

procedure TMacMascotWindow.ApplyTransparency;
{$IFDEF DARWIN}
var
  View: NSView;
  Win:  NSWindow;
{$ENDIF}
begin
{$IFDEF DARWIN}
  if FTransparencyApplied then Exit;
  View := NSView(FForm.Handle);
  Win  := View.window;
  if not Assigned(Win) then Exit;
  Win.setOpaque(False);
  Win.setBackgroundColor(NSColor.clearColor);
  NSViewWithBGColor(FForm.Handle).setBackgroundColor(NSColor.clearColor);
  FForm.Invalidate;
  FTransparencyApplied := True;
{$ENDIF}
end;

procedure TMacMascotWindow.SetImage(APNG: TPortableNetworkGraphic; AWidth, AHeight: Integer);
begin
  FWidth  := AWidth;
  FHeight := AHeight;
  FImgControl.Width  := AWidth;
  FImgControl.Height := AHeight;
  // Assign PNG directly so the Cocoa backend renders with alpha channel intact.
  FImgControl.Picture.Graphic := APNG;
  FForm.SetBounds(FLeft, FTop, AWidth, AHeight);
  FImgControl.Repaint;
end;

procedure TMacMascotWindow.SetPosition(AScreenX, AScreenY: Integer);
begin
  FLeft := AScreenX;
  FTop  := AScreenY;
  FForm.SetBounds(AScreenX, AScreenY, FWidth, FHeight);
end;

procedure TMacMascotWindow.Show;
begin
  if not FForm.Visible then
    FForm.Show;
  ApplyTransparency;
end;

procedure TMacMascotWindow.Hide;
begin
  FForm.Hide;
end;

procedure TMacMascotWindow.Dispose;
begin
  FForm.Close;
  FreeAndNil(FForm);
end;

end.
