{$mode objfpc}{$H+}
unit uTypes;

// Common types and constants shared across all units.

interface

const
  TICK_INTERVAL = 40; // milliseconds per tick (25 FPS)

  // Default image set
  DEFAULT_IMAGE_SET = 'Shimeji';

  // Directory paths (relative to executable)
  CONF_DIR = 'conf';
  IMG_DIR  = 'img';
  RES_DIR  = 'res';

  // Config file names
  ACTIONS_XML   = 'actions.xml';
  BEHAVIORS_XML = 'behaviors.xml';
  SETTINGS_JSON = 'settings.json';

  // Lock file for single-instance control (Mac)
  LOCK_FILE = '/tmp/ShimejiPN.lock';

type
  // Simple 2D point with integer coordinates
  TIntPoint = record
    X: Integer;
    Y: Integer;
  end;

  // Simple 2D rectangle with integer coordinates
  TIntRect = record
    Left:   Integer;
    Top:    Integer;
    Right:  Integer;
    Bottom: Integer;
  end;

function MakePoint(AX, AY: Integer): TIntPoint;
function MakeRect(ALeft, ATop, ARight, ABottom: Integer): TIntRect;
function RectWidth(const R: TIntRect): Integer;
function RectHeight(const R: TIntRect): Integer;
function RectContains(const R: TIntRect; AX, AY: Integer): Boolean;

implementation

function MakePoint(AX, AY: Integer): TIntPoint;
begin
  Result.X := AX;
  Result.Y := AY;
end;

function MakeRect(ALeft, ATop, ARight, ABottom: Integer): TIntRect;
begin
  Result.Left   := ALeft;
  Result.Top    := ATop;
  Result.Right  := ARight;
  Result.Bottom := ABottom;
end;

function RectWidth(const R: TIntRect): Integer;
begin
  Result := R.Right - R.Left;
end;

function RectHeight(const R: TIntRect): Integer;
begin
  Result := R.Bottom - R.Top;
end;

function RectContains(const R: TIntRect; AX, AY: Integer): Boolean;
begin
  Result := (AX >= R.Left) and (AX < R.Right) and (AY >= R.Top) and (AY < R.Bottom);
end;

end.
