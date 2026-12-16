unit FLDBGrid;

{ TFLDBGrid - data-aware grid for the FLSuite (Lazarus/Windows).
  Port of the SMDBGrid ideas on LCL TDBGrid; all code written from scratch.
  Code and identifiers in English; documentation in README.md (EN/IT).

  Footer technique: GetClientRect is virtually shortened by the footer
  height so rows never paint under the strip; DrawFooterRow paints the
  strip at the end of Paint (inside the real client area, above the
  non-client scrollbars). }

{$mode delphi}{$H+}

interface

uses
  Classes, SysUtils, Variants, Types, TypInfo, IniFiles, DB, Graphics,
  Controls, Forms, Grids, DBGrids, StdCtrls, LCLType;

type
  { Same shape as SMDBGrid.OnGetCellParams: called before a data cell is
    painted; Background is what the cell will be filled with. }
  TFLGetCellParamsEvent = procedure(Sender: TObject; Field: TField;
    AFont: TFont; var Background: TColor; Highlight: Boolean) of object;

  { Same shape as SMDBGrid.TSMFooterType. Note: ftCustom also exists in
    DB.TFieldType - inside this unit the local declaration wins; other
    units must qualify or avoid the bare identifier. }
  TFLFooterType = (ftCustom, ftSum, ftCount, ftAverage, ftMin, ftMax);

  { Same member names as SMDBGrid.TExOptions so the future API matches;
    only eoShowFooter is implemented so far, the rest are reserved. }
  TFLExOption = (eoAutoWidth, eoBooleanAsCheckBox, eoCheckBoxSelect,
    eoCellHint, eoDisableDelete, eoDisableInsert, eoDrawGraphicField,
    eoENTERlikeTAB, eoFixedLikeColumn, eoKeepSelection, eoLayout, eoRowSizing,
    eoSelectedTitle, eoShowFooter, eoShowGlyphs, eoShowLookup, eoShowRecNo,
    eoStandardPopup, eoTitleButtons, eoAutoSave, eoAutoLoad, eoDrawBands,
    eoHotTrack, eoBLOBEditor, eoBandsOverTitles, eoRowHeightAutofit,
    eoTitleWordWrap, eoShowFilterBar, eoAnyKeyFilter, eoFilterAutoApply,
    eoTitleLines, eoCellWordWrap);
  TFLExOptions = set of TFLExOption;

  { Same shape as SMDBGrid.TDrawFooterCellEvent. }
  TFLDrawFooterCellEvent = procedure(Sender: TObject; Canvas: TCanvas;
    FooterCellRect: TRect; Field: TField; var FooterText: string;
    var DefaultDrawing: Boolean) of object;

  { Row-level veto for the active filters (SMDBGrid.OnFilterApply): called
    once per filtered column for every record; set Accept := False to hide
    the record. When assigned, it replaces the built-in text matching. }
  TFLFilterApplyEvent = procedure(Sender: TObject; Field: TField;
    const FilterString: string; var Accept: Boolean) of object;

  TFLDBGrid = class;

  { Grid column taking part in the footer; instances are created by
    TFLDBGrid.CreateColumns, so even auto-generated columns are TFLColumn. }
  TFLColumn = class(TColumn)
  private
    FFooterType: TFLFooterType;
    FFooterText: string;
    FFooterValue: Variant;
    FBandIndex: Integer;
    FFilterValue: string;
    FFilterList: TStringList;
    FFilterable: Boolean;
    procedure SetFooterType(Value: TFLFooterType);
    procedure SetFooterText(const Value: string);
    procedure SetFooterValue(const Value: Variant);
    procedure SetBandIndex(Value: Integer);
    procedure SetFilterValue(const Value: string);
    function GetFilterList: TStrings;
    procedure SetFilterList(Value: TStrings);
    procedure SetFilterable(Value: Boolean);
    procedure ColumnChanged;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    { Computed by TFLDBGrid.CalculateTotals (manual for ftCustom). }
    property FooterValue: Variant read FFooterValue write SetFooterValue;
  published
    property FooterType: TFLFooterType read FFooterType write SetFooterType
      default ftCustom;
    property FooterText: string read FFooterText write SetFooterText;
    { Index in Bands of the group header this column belongs to; -1 = none. }
    property BandIndex: Integer read FBandIndex write SetBandIndex default -1;
    { Text of this column's filter cell in the filter bar. Matching is a
      case-insensitive substring of the displayed text; a leading '=' asks
      for an exact match. Empty = column not filtered. }
    property FilterValue: string read FFilterValue write SetFilterValue;
    { Values offered by the drop-down of the filter editor (the application
      fills it, typically with a SELECT DISTINCT of the field). }
    property FilterList: TStrings read GetFilterList write SetFilterList;
    { False = no filter cell and FilterValue is ignored. }
    property Filterable: Boolean read FFilterable write SetFilterable
      default True;
  end;

  TFLDBGrid = class(TDBGrid)
  private
    FOnGetCellParams: TFLGetCellParamsEvent;
    FExOptions: TFLExOptions;
    FFooterColor: TColor;
    FFooterHeight: Integer;
    FOnUpdateFooter: TNotifyEvent;
    FOnDrawFooterCell: TFLDrawFooterCellEvent;
    FBands: TStringList; // FPC TStrings has no OnChange, TStringList does
    FBandsFont: TFont;
    FOnFilterChanged: TNotifyEvent;
    FOnFilterApply: TFLFilterApplyEvent;
    FFilterColor: TColor;
    FFilterHeight: Integer;
    { One editor shared by every filter cell, positioned over the cell being
      edited (same technique as SMDBGrid's CmbFilter). }
    FFilterEdit: TComboBox;
    FFilterColumn: TFLColumn;
    FSortColumn: TFLColumn;
    FSortDescending: Boolean;
    FAutoSort: Boolean;
    FLayoutFile: string;
    FShowSortMark: Boolean;
    FSortMarkColor: TColor;
    FFilterHooked: Boolean;
    FFilterHookedSet: TDataSet;
    FPrevOnFilterRecord: TFilterRecordEvent;
    { Reused between cells: OnGetCellParams hands out a font per cell. }
    FCellFont: TFont;
    procedure SetExOptions(Value: TFLExOptions);
    procedure SetFooterColor(Value: TColor);
    procedure SetFooterHeight(Value: Integer);
    procedure SetBands(Value: TStrings);
    function GetBands: TStrings;
    procedure SetBandsFont(Value: TFont);
    procedure SetFilterColor(Value: TColor);
    procedure SetFilterHeight(Value: Integer);
    procedure BandsChanged(Sender: TObject);
    procedure BandsFontChanged(Sender: TObject);
    function BandsActive: Boolean;
    function FilterBarActive: Boolean;
    procedure DrawSortMark(aCol, aRow: Integer; const ARect: TRect);
    procedure UpdateTitleState;
    procedure UpdateBandState; // kept as an alias of UpdateTitleState
    procedure DrawTitleOverlay(aCol, aRow: Integer; aRect: TRect;
      aState: TGridDrawState);
    procedure DrawBandStrip(aCol: Integer; const ARect: TRect);
    procedure DrawFilterStrip(aCol: Integer; const ARect: TRect);
    function EffectiveFooterHeight: Integer;
    function EffectiveFilterHeight: Integer;
    function GetFooterRect: TRect;
    function FooterCellText(AColumn: TFLColumn): string;
    function ActiveDataSet: TDataSet;
    function FiltersEmpty: Boolean;
    procedure HookFilter;
    procedure UnhookFilter;
    procedure DoFilterRecord(DataSet: TDataSet; var Accept: Boolean);
    procedure HideFilterEdit;
    procedure RestoreFilterFocus(Data: PtrInt);
    procedure PositionFilterEdit;
    procedure FilterEditApply;
    procedure FilterEditChange(Sender: TObject);
    procedure FilterEditExit(Sender: TObject);
    procedure FilterEditKeyDown(Sender: TObject; var Key: Word;
      Shift: TShiftState);
  protected
    function CreateColumns: TGridColumns; override;
    function GetClientRect: TRect; override;
    procedure LayoutChanged; override;
    procedure LinkActive(Value: Boolean); override;
    procedure Loaded; override;
    procedure TopLeftChanged; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState;
      X, Y: Integer); override;
    procedure DrawCell(aCol, aRow: Integer; aRect: TRect;
      aState: TGridDrawState); override;
    procedure Paint; override;
    procedure PrepareCanvas(aCol, aRow: Integer;
      aState: TGridDrawState); override;
    procedure DrawFooterRow;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { Scans the dataset and fills FooterValue of every column whose
      FooterType is ftSum/ftCount/ftAverage/ftMin/ftMax; fires OnUpdateFooter
      first so applications can set ftCustom values. Call it after opening
      or changing the data (SMDBGrid does the same). }
    procedure CalculateTotals;
    { Re-applies the column filters to the dataset: hooks OnFilterRecord and
      sets DataSet.Filtered (only with eoFilterAutoApply); always fires
      OnFilterChanged. FilterValue changes alone do not filter. }
    procedure ApplyFilter;
    { Empties FilterValue of every column and re-applies. }
    procedure ClearFilters;
    { Opens the filter editor over the filter cell of AColumn (the mouse
      does it when the strip is clicked); useful from a keyboard shortcut. }
    procedure ShowFilterEditor(AColumn: TFLColumn);

    { Sorts on AColumn through the dataset's own SortedFields (Zeos,
      ClientDataSet, ...) and shows the arrow on its title. }
    procedure SortByColumn(AColumn: TColumn; ADescending: Boolean);

    { Writes/reads column width, visibility and order to/from an INI file
      (LayoutFile when the argument is empty); eoAutoSave/eoAutoLoad call
      them from Destroy and Loaded. }
    procedure SaveLayout(const AFileName: string = '');
    procedure LoadLayout(const AFileName: string = '');
    function ColumnLayoutKey(AColumn: TColumn; AIndex: Integer): string;

    { The column the user sorted last (AutoSort), nil if none. }
    property SortColumn: TFLColumn read FSortColumn;
    property SortDescending: Boolean read FSortDescending;
  published
    property ExOptions: TFLExOptions read FExOptions write SetExOptions
      default [];
    property FooterColor: TColor read FFooterColor write SetFooterColor
      default clBtnFace;
    { 0 = auto height (DefaultRowHeight + 3). }
    property FooterHeight: Integer read FFooterHeight write SetFooterHeight
      default 0;
    { Band captions by index (BandIndex on the columns); needs eoDrawBands. }
    property Bands: TStrings read GetBands write SetBands;
    property BandsFont: TFont read FBandsFont write SetBandsFont;
    { Filter bar (eoShowFilterBar): strip under the title captions. }
    property FilterColor: TColor read FFilterColor write SetFilterColor
      default clInfoBk;
    { Height of the filter strip; 0 = height of the editor control. }
    property FilterHeight: Integer read FFilterHeight write SetFilterHeight
      default 0;
    property OnUpdateFooter: TNotifyEvent read FOnUpdateFooter
      write FOnUpdateFooter;
    property OnDrawFooterCell: TFLDrawFooterCellEvent read FOnDrawFooterCell
      write FOnDrawFooterCell;
    property OnGetCellParams: TFLGetCellParamsEvent read FOnGetCellParams
      write FOnGetCellParams;
    { INI file used by SaveLayout/LoadLayout and by eoAutoSave/eoAutoLoad. }
    property LayoutFile: string read FLayoutFile write FLayoutFile;
    { Title click sorts through the dataset (see SortByColumn). }
    property AutoSort: Boolean read FAutoSort write FAutoSort default False;
    property ShowSortMark: Boolean read FShowSortMark write FShowSortMark
      default True;
    property SortMarkColor: TColor read FSortMarkColor write FSortMarkColor
      default clGrayText;
    { Fired after every filter change (ApplyFilter): good place for
      CalculateTotals. }
    property OnFilterChanged: TNotifyEvent read FOnFilterChanged
      write FOnFilterChanged;
    property OnFilterApply: TFLFilterApplyEvent read FOnFilterApply
      write FOnFilterApply;
  end;

implementation

{ ------------------------------ TFLColumn -------------------------------- }

constructor TFLColumn.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FFooterType := ftCustom;
  FBandIndex := -1;
  FFilterable := True;
  FFilterValue := '';
  FFilterList := TStringList.Create;
end;

destructor TFLColumn.Destroy;
begin
  FFilterList.Free;
  inherited Destroy;
end;

procedure TFLColumn.ColumnChanged;
begin
  Changed(False); // same notification TGridColumn uses: the grid repaints
end;

procedure TFLColumn.SetFooterType(Value: TFLFooterType);
begin
  if FFooterType = Value then
    Exit;
  FFooterType := Value;
  ColumnChanged;
end;

procedure TFLColumn.SetFooterText(const Value: string);
begin
  if FFooterText = Value then
    Exit;
  FFooterText := Value;
  ColumnChanged;
end;

procedure TFLColumn.SetFooterValue(const Value: Variant);
begin
  FFooterValue := Value;
  ColumnChanged;
end;

procedure TFLColumn.SetBandIndex(Value: Integer);
begin
  if FBandIndex = Value then
    Exit;
  FBandIndex := Value;
  ColumnChanged;
end;

procedure TFLColumn.SetFilterValue(const Value: string);
begin
  if FFilterValue = Value then
    Exit;
  FFilterValue := Value;
  ColumnChanged;
end;

function TFLColumn.GetFilterList: TStrings;
begin
  Result := FFilterList;
end;

procedure TFLColumn.SetFilterList(Value: TStrings);
begin
  FFilterList.Assign(Value);
  ColumnChanged;
end;

procedure TFLColumn.SetFilterable(Value: Boolean);
begin
  if FFilterable = Value then
    Exit;
  FFilterable := Value;
  ColumnChanged;
end;

{ ------------------------------- TFLDBGrid ------------------------------- }

constructor TFLDBGrid.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FExOptions := [];
  FFooterColor := clBtnFace;
  FFilterColor := clInfoBk;
  FShowSortMark := True;
  FSortMarkColor := clGrayText;
  FCellFont := TFont.Create;
  FBands := TStringList.Create;
  FBands.OnChange := BandsChanged;
  FBandsFont := TFont.Create;
  FBandsFont.OnChange := BandsFontChanged;
  FFilterEdit := TComboBox.Create(Self);
  FFilterEdit.Parent := Self;
  FFilterEdit.Visible := False;
  FFilterEdit.Style := csSimple;
  FFilterEdit.AutoComplete := False;
  FFilterEdit.AutoDropDown := False;
  FFilterEdit.OnChange := FilterEditChange;
  FFilterEdit.OnExit := FilterEditExit;
  FFilterEdit.OnKeyDown := FilterEditKeyDown;
end;

destructor TFLDBGrid.Destroy;
begin
  if (eoAutoSave in FExOptions) and (FLayoutFile <> '') then
    SaveLayout; // columns are still here; inherited Destroy frees them
  UnhookFilter;
  FCellFont.Free;
  FBandsFont.Free;
  FBands.Free;
  inherited Destroy;
end;

function TFLDBGrid.CreateColumns: TGridColumns;
begin
  Result := TDBGridColumns.Create(Self, TFLColumn);
end;

{ ------------------------------ properties ------------------------------- }

procedure TFLDBGrid.SetExOptions(Value: TFLExOptions);
var
  LHadFilterBar: Boolean;
begin
  if FExOptions = Value then
    Exit;
  LHadFilterBar := FilterBarActive;
  FExOptions := Value;
  if LHadFilterBar and not FilterBarActive then
    HideFilterEdit;
  UpdateTitleState;
  Invalidate;
end;

procedure TFLDBGrid.SetFooterColor(Value: TColor);
begin
  if FFooterColor = Value then
    Exit;
  FFooterColor := Value;
  Invalidate;
end;

procedure TFLDBGrid.SetFooterHeight(Value: Integer);
begin
  if FFooterHeight = Value then
    Exit;
  FFooterHeight := Value;
  LayoutChanged;
end;

function TFLDBGrid.GetBands: TStrings;
begin
  Result := FBands;
end;

procedure TFLDBGrid.SetBands(Value: TStrings);
begin
  FBands.Assign(Value);
end;

procedure TFLDBGrid.BandsChanged(Sender: TObject);
begin
  UpdateTitleState;
  Invalidate;
end;

procedure TFLDBGrid.SetBandsFont(Value: TFont);
begin
  FBandsFont.Assign(Value);
end;

procedure TFLDBGrid.BandsFontChanged(Sender: TObject);
begin
  Invalidate;
end;

procedure TFLDBGrid.SetFilterColor(Value: TColor);
begin
  if FFilterColor = Value then
    Exit;
  FFilterColor := Value;
  Invalidate;
end;

procedure TFLDBGrid.SetFilterHeight(Value: Integer);
begin
  if FFilterHeight = Value then
    Exit;
  FFilterHeight := Value;
  LayoutChanged;
end;

{ -------------------------------- geometry ------------------------------- }

function TFLDBGrid.ActiveDataSet: TDataSet;
begin
  Result := nil;
  if (DataSource <> nil) and DataSource.DataSet.Active then
    Result := DataSource.DataSet;
end;

function TFLDBGrid.BandsActive: Boolean;
begin
  Result := (FBands <> nil) and (eoDrawBands in FExOptions) and
    (dgTitles in Options) and (FBands.Count > 0);
end;

function TFLDBGrid.FilterBarActive: Boolean;
begin
  Result := (FFilterEdit <> nil) and (eoShowFilterBar in FExOptions) and
    (dgTitles in Options);
end;

function TFLDBGrid.EffectiveFooterHeight: Integer;
begin
  if FFooterHeight > 0 then
    Result := FFooterHeight
  else
    Result := DefaultRowHeight + 3;
end;

function TFLDBGrid.EffectiveFilterHeight: Integer;
begin
  if FFilterHeight > 0 then
    Result := FFilterHeight
  else if (FFilterEdit <> nil) and (FFilterEdit.Height > 0) then
    Result := FFilterEdit.Height
  else
    Result := DefaultRowHeight;
end;

procedure TFLDBGrid.UpdateTitleState;
var
  LHeight: Integer;
begin
  if not (dgTitles in Options) then
    Exit;
  LHeight := DefaultRowHeight;
  if BandsActive then
    Inc(LHeight, DefaultRowHeight);
  if FilterBarActive then
    Inc(LHeight, EffectiveFilterHeight);
  // the title row holds bands + captions + filter strip
  if RowHeights[0] <> LHeight then
    RowHeights[0] := LHeight;
end;

procedure TFLDBGrid.UpdateBandState;
begin
  UpdateTitleState;
end;

function TFLDBGrid.GetClientRect: TRect;
begin
  Result := inherited GetClientRect;
  if eoShowFooter in FExOptions then
    Dec(Result.Bottom, EffectiveFooterHeight); // rows stop above the footer
end;

function TFLDBGrid.GetFooterRect: TRect;
begin
  Result := inherited GetClientRect;
  Result.Top := Result.Bottom - EffectiveFooterHeight;
end;

{ -------------------------------- overrides ------------------------------ }

procedure TFLDBGrid.LayoutChanged;
begin
  inherited LayoutChanged;
  UpdateTitleState;
  if (FFilterEdit <> nil) and FFilterEdit.Visible then
    PositionFilterEdit; // never hide it here: the user may be typing
end;

procedure TFLDBGrid.TopLeftChanged;
begin
  inherited TopLeftChanged;
  if (FFilterEdit <> nil) and FFilterEdit.Visible then
    PositionFilterEdit;
end;

procedure TFLDBGrid.LinkActive(Value: Boolean);
begin
  inherited LinkActive(Value);
  UpdateTitleState;
  // a close/re-open (a sort done in OnTitleClick) drops the dataset cursor on
  // an unfiltered row: re-apply so the grid shows matching records only
  if Value and not (csLoading in ComponentState) and
    (FFilterHooked or not FiltersEmpty) then
    ApplyFilter;
end;

procedure TFLDBGrid.PrepareCanvas(aCol, aRow: Integer; aState: TGridDrawState);
var
  LIndex: Integer;
  LColumn: TFLColumn;
  LBackground: TColor;
  LHighlight: Boolean;
begin
  inherited PrepareCanvas(aCol, aRow, aState);
  if not Assigned(FOnGetCellParams) then
    Exit;
  if aRow < FixedRows then
    Exit; // fixed rows are titles and the filter strip: no cell params
  LIndex := ColumnIndexFromGridColumn(aCol);
  if (LIndex < 0) or (LIndex >= Columns.Count) then
    Exit;
  if not (Columns[LIndex] is TFLColumn) then
    Exit;
  LColumn := TFLColumn(Columns[LIndex]);
  if not Assigned(LColumn.Field) then
    Exit;
  LHighlight := gdSelected in aState;
  FCellFont.Assign(Canvas.Font);
  try
    LBackground := Canvas.Brush.Color;
    FOnGetCellParams(Self, LColumn.Field, FCellFont, LBackground, LHighlight);
    Canvas.Font.Assign(FCellFont);
    Canvas.Brush.Color := LBackground;
  finally
    FCellFont.Assign(Font);
  end;
end;

procedure TFLDBGrid.DrawCell(aCol, aRow: Integer; aRect: TRect;
  aState: TGridDrawState);
begin
  inherited DrawCell(aCol, aRow, aRect, aState);
  if (aRow = 0) and (dgTitles in Options) then
    DrawTitleOverlay(aCol, aRow, aRect, aState);
end;

procedure TFLDBGrid.DrawTitleOverlay(aCol, aRow: Integer; aRect: TRect;
  aState: TGridDrawState);
var
  LCaption: TRect;
begin
  LCaption := aRect;
  if BandsActive then
    Inc(LCaption.Top, DefaultRowHeight);
  if FilterBarActive then
    Dec(LCaption.Bottom, EffectiveFilterHeight);
  if (LCaption.Bottom > LCaption.Top) and (BandsActive or FilterBarActive) then
  begin
    // LCL centres the caption over the whole title row: keep it in its slice
    PrepareCanvas(aCol, aRow, aState);
    Canvas.FillRect(LCaption);
    DrawColumnText(aCol, aRow, LCaption, aState);
  end;
  if BandsActive then
    DrawBandStrip(aCol, aRect);
  if FShowSortMark then
    DrawSortMark(aCol, aRow, LCaption);
  if FilterBarActive then
    DrawFilterStrip(aCol, aRect);
end;

procedure TFLDBGrid.DrawBandStrip(aCol: Integer; const ARect: TRect);
var
  LIndex, LPrev, LNext, LBand: Integer;
  LStrip: TRect;
  LText: string;
begin
  LIndex := ColumnIndexFromGridColumn(aCol);
  if (LIndex < 0) or (LIndex >= Columns.Count) then
    Exit;
  if not (Columns[LIndex] is TFLColumn) then
    Exit;
  LBand := TFLColumn(Columns[LIndex]).BandIndex;
  if (LBand < 0) or (LBand >= FBands.Count) then
    Exit;

  // the caption is drawn only by the first column of the run, centred over
  // the whole run; every column still fills its own slice
  LStrip := Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + DefaultRowHeight);
  LPrev := -1;
  if aCol > FixedCols then
    LPrev := ColumnIndexFromGridColumn(aCol - 1);
  if (LPrev >= 0) and (LPrev < Columns.Count) and
    (Columns[LPrev] is TFLColumn) and
    (TFLColumn(Columns[LPrev]).BandIndex = LBand) and Columns[LPrev].Visible then
    LText := '' // not the first column of the run
  else
  begin
    LText := FBands[LBand];
    LNext := LIndex + 1;
    while (LNext < Columns.Count) and (Columns[LNext] is TFLColumn) and
      (TFLColumn(Columns[LNext]).BandIndex = LBand) and Columns[LNext].Visible do
    begin
      LStrip.Right := CellRect(GridColumnFromColumnIndex(LNext), 0).Right;
      Inc(LNext);
    end;
  end;

  if Columns[LIndex].Title.Color <> clNone then
    Canvas.Brush.Color := Columns[LIndex].Title.Color
  else
    Canvas.Brush.Color := clBtnFace;
  Canvas.FillRect(LStrip);
  Canvas.Pen.Color := clBtnShadow;
  Canvas.MoveTo(LStrip.Left, LStrip.Bottom - 1);
  Canvas.LineTo(LStrip.Right, LStrip.Bottom - 1);
  if LText <> '' then
  begin
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Assign(FBandsFont);
    Canvas.TextRect(LStrip, LStrip.Left + 2, LStrip.Top +
      (LStrip.Bottom - LStrip.Top - Canvas.TextHeight('Wg')) div 2, LText);
    Canvas.Brush.Style := bsSolid;
    Canvas.Font.Assign(Font);
  end;
end;

procedure TFLDBGrid.DrawFilterStrip(aCol: Integer; const ARect: TRect);
var
  LIndex: Integer;
  LStrip: TRect;
  LText: string;
begin
  LStrip := Rect(ARect.Left, ARect.Bottom - EffectiveFilterHeight, ARect.Right,
    ARect.Bottom);
  Canvas.Brush.Color := FFilterColor;
  Canvas.FillRect(LStrip);
  Canvas.Pen.Color := clBtnShadow;
  Canvas.MoveTo(LStrip.Left, LStrip.Top);
  Canvas.LineTo(LStrip.Right, LStrip.Top);

  LIndex := ColumnIndexFromGridColumn(aCol);
  if (LIndex < 0) or (LIndex >= Columns.Count) or
    not (Columns[LIndex] is TFLColumn) then
    Exit;
  if not TFLColumn(Columns[LIndex]).Filterable then
    Exit;
  LText := TFLColumn(Columns[LIndex]).FilterValue;
  if LText = '' then
    Exit;
  InflateRect(LStrip, -3, -1);
  Canvas.Brush.Style := bsClear;
  Canvas.Font.Assign(Font);
  Canvas.TextRect(LStrip, LStrip.Left + 1, LStrip.Top +
    (LStrip.Bottom - LStrip.Top - Canvas.TextHeight('Wg')) div 2, LText);
  Canvas.Brush.Style := bsSolid;
end;

procedure TFLDBGrid.MouseDown(Button: TMouseButton; Shift: TShiftState;
  X, Y: Integer);
var
  LCell: TGridCoord;
  LRect: TRect;
  LIndex, LTop: Integer;
begin
  if (Button = mbLeft) and (dgTitles in Options) then
  begin
    LCell := MouseCoord(X, Y);
    if LCell.Y = 0 then
    begin
      LRect := CellRect(LCell.X, 0);
      LIndex := ColumnIndexFromGridColumn(LCell.X);
      // the filter strip sits in the bottom slice of the title row
      if FilterBarActive and (Y >= LRect.Bottom - EffectiveFilterHeight) then
      begin
        if (LIndex >= 0) and (LIndex < Columns.Count) and
          (Columns[LIndex] is TFLColumn) and
          TFLColumn(Columns[LIndex]).Filterable then
        begin
          ShowFilterEditor(TFLColumn(Columns[LIndex]));
          Exit; // no sort, no cell selection
        end;
      end
      else if FAutoSort then
      begin
        LTop := LRect.Top;
        if BandsActive then
          Inc(LTop, DefaultRowHeight); // the band strip is not clickable
        if (Y >= LTop) and (Y < LRect.Bottom) and (LIndex >= 0) and
          (LIndex < Columns.Count) and (Columns[LIndex].FieldName <> '') then
        begin
          if FSortColumn = Columns[LIndex] then
            SortByColumn(Columns[LIndex], not FSortDescending)
          else
            SortByColumn(Columns[LIndex], False);
        end;
      end;
    end;
  end;
  inherited MouseDown(Button, Shift, X, Y); // OnTitleClick still fires
end;

procedure TFLDBGrid.Paint;
begin
  inherited Paint;
  if eoShowFooter in FExOptions then
    DrawFooterRow;
end;

{ -------------------------------- footer --------------------------------- }

function TFLDBGrid.FooterCellText(AColumn: TFLColumn): string;
var
  LAt: Integer;
  LFormat: string;
begin
  Result := AColumn.FooterText;
  LAt := Pos('%', Result);
  if LAt > 0 then
  begin
    LFormat := AColumn.FooterText;
    AColumn.FooterText := StringReplace(LFormat, '%',
      VarToStr(AColumn.FooterValue), []);
    try
      Result := AColumn.FooterText;
    finally
      AColumn.FooterText := LFormat;
    end;
  end
  else if Result = '' then
    Result := VarToStr(AColumn.FooterValue);
end;

procedure TFLDBGrid.DrawFooterRow;
var
  LRect, LCell: TRect;
  LIndex, LGridCol, LY: Integer;
  LColumn: TFLColumn;
  LText: string;
  LDefault: Boolean;
begin
  LRect := GetFooterRect;
  if LRect.Bottom <= LRect.Top then
    Exit;
  Canvas.Brush.Color := FFooterColor;
  Canvas.FillRect(LRect);
  Canvas.Pen.Color := clBtnShadow;
  Canvas.MoveTo(LRect.Left, LRect.Top);
  Canvas.LineTo(LRect.Right, LRect.Top);
  for LIndex := 0 to Columns.Count - 1 do
  begin
    if not (Columns[LIndex] is TFLColumn) or not Columns[LIndex].Visible then
      Continue;
    LColumn := TFLColumn(Columns[LIndex]);
    LGridCol := GridColumnFromColumnIndex(LIndex);
    if LGridCol < 0 then
      Continue;
    LCell := CellRect(LGridCol, 0);
    LCell.Top := LRect.Top;
    LCell.Bottom := LRect.Bottom;
    if (LCell.Right <= 0) or (LCell.Left >= LRect.Right) then
      Continue;
    if LCell.Left < LRect.Left then
      LCell.Left := LRect.Left;
    if LCell.Right > LRect.Right then
      LCell.Right := LRect.Right;
    LText := FooterCellText(LColumn);
    LDefault := True;
    if Assigned(FOnDrawFooterCell) then
      FOnDrawFooterCell(Self, Canvas, LCell, LColumn.Field, LText, LDefault);
    if not LDefault then
      Continue;
    Canvas.Pen.Color := clBtnShadow;
    Canvas.MoveTo(LCell.Left, LCell.Top + 1);
    Canvas.LineTo(LCell.Left, LCell.Bottom);
    if LText = '' then
      Continue;
    InflateRect(LCell, -3, -1);
    LY := LCell.Top + (LCell.Bottom - LCell.Top - Canvas.TextHeight('Wg')) div 2;
    Canvas.Brush.Style := bsClear;
    Canvas.Font.Assign(Font);
    Canvas.TextRect(LCell, LCell.Left + 1, LY, LText);
    Canvas.Brush.Style := bsSolid;
  end;
end;

procedure TFLDBGrid.CalculateTotals;
var
  LDataSet: TDataSet;
  LBookmark: TBookmark;
  LIndex, LCount: Integer;
  LColumn: TFLColumn;
  LValue, LSum, LMin, LMax: Double;
  LLow, LHigh, LText: string;
  LIsText: Boolean;
begin
  if Assigned(FOnUpdateFooter) then
    FOnUpdateFooter(Self);
  LDataSet := ActiveDataSet;
  if not Assigned(LDataSet) then
    Exit;
  LDataSet.DisableControls;
  LBookmark := LDataSet.Bookmark;
  try
    for LIndex := 0 to Columns.Count - 1 do
    begin
      if not (Columns[LIndex] is TFLColumn) then
        Continue;
      LColumn := TFLColumn(Columns[LIndex]);
      if (LColumn.FooterType = ftCustom) or not Assigned(LColumn.Field) then
        Continue;
      // Zeos maps SQLite TEXT to ftMemo: anything non numeric is text
      LIsText := not (LColumn.Field is TNumericField);
      LSum := 0;
      LMin := 0;
      LMax := 0;
      LCount := 0;
      LLow := '';
      LHigh := '';
      LDataSet.First;
      while not LDataSet.Eof do
      begin
        if LIsText then
        begin
          LText := LColumn.Field.AsString;
          if (LLow = '') or (LText < LLow) then
            LLow := LText;
          if (LHigh = '') or (LText > LHigh) then
            LHigh := LText;
        end
        else
        begin
          LValue := LColumn.Field.AsFloat;
          if LCount = 0 then
          begin
            LMin := LValue;
            LMax := LValue;
          end
          else
          begin
            if LValue < LMin then
              LMin := LValue;
            if LValue > LMax then
              LMax := LValue;
          end;
          LSum := LSum + LValue;
        end;
        Inc(LCount);
        LDataSet.Next;
      end;
      case LColumn.FooterType of
        ftCount: LColumn.FooterValue := LCount;
        ftSum: LColumn.FooterValue := LSum;
        ftAverage: if LCount > 0 then
            LColumn.FooterValue := LSum / LCount;
        ftMin: if LIsText then
            LColumn.FooterValue := LLow
          else
            LColumn.FooterValue := LMin;
        ftMax: if LIsText then
            LColumn.FooterValue := LHigh
          else
            LColumn.FooterValue := LMax;
      end;
    end;
  finally
    if (LBookmark <> nil) and LDataSet.BookmarkValid(LBookmark) then
      LDataSet.GotoBookmark(LBookmark);
    if LBookmark <> nil then
      LDataSet.FreeBookmark(LBookmark);
    LDataSet.EnableControls;
  end;
end;

{ -------------------------------- filters -------------------------------- }

function TFLDBGrid.FiltersEmpty: Boolean;
var
  LIndex: Integer;
begin
  Result := True;
  for LIndex := 0 to Columns.Count - 1 do
    if (Columns[LIndex] is TFLColumn) and TFLColumn(Columns[LIndex]).Filterable and
      (Trim(TFLColumn(Columns[LIndex]).FilterValue) <> '') then
    begin
      Result := False;
      Exit;
    end;
end;

procedure TFLDBGrid.HookFilter;
var
  LDataSet: TDataSet;
begin
  LDataSet := ActiveDataSet;
  if not Assigned(LDataSet) then
    Exit;
  if FFilterHooked and (FFilterHookedSet = LDataSet) then
    Exit;
  UnhookFilter;
  FFilterHookedSet := LDataSet;
  FPrevOnFilterRecord := LDataSet.OnFilterRecord;
  LDataSet.OnFilterRecord := DoFilterRecord;
  FFilterHooked := True;
end;

procedure TFLDBGrid.UnhookFilter;
begin
  if FFilterHooked and (FFilterHookedSet <> nil) then
    FFilterHookedSet.OnFilterRecord := FPrevOnFilterRecord;
  FFilterHooked := False;
  FFilterHookedSet := nil;
  FPrevOnFilterRecord := nil;
end;

procedure TFLDBGrid.DoFilterRecord(DataSet: TDataSet; var Accept: Boolean);
var
  LIndex: Integer;
  LColumn: TFLColumn;
  LNeedle, LHay: string;
  LApplyAccept: Boolean;
begin
  Accept := True;
  for LIndex := 0 to Columns.Count - 1 do
  begin
    if not (Columns[LIndex] is TFLColumn) then
      Continue;
    LColumn := TFLColumn(Columns[LIndex]);
    if not LColumn.Filterable or not Assigned(LColumn.Field) then
      Continue;
    LNeedle := Trim(LColumn.FilterValue);
    if LNeedle = '' then
      Continue;
    if Assigned(FOnFilterApply) then
    begin
      LApplyAccept := True;
      FOnFilterApply(Self, LColumn.Field, LNeedle, LApplyAccept);
      if not LApplyAccept then
      begin
        Accept := False;
        Exit;
      end;
      Continue; // the application owns the comparison
    end;
    // AsString, not DisplayText: Zeos evaluates OnFilterRecord in a temporary
    // dataset state where the display layer has no row to format.
    LHay := LColumn.Field.AsString;
    if LNeedle[1] = '=' then
      Accept := SameText(Copy(LNeedle, 2, MaxInt), LHay)
    else
      Accept := Pos(AnsiLowerCase(LNeedle), AnsiLowerCase(LHay)) > 0;
    if not Accept then
      Exit;
  end;
  // chain a filter handler the application installed before us
  if Assigned(FPrevOnFilterRecord) then
    FPrevOnFilterRecord(DataSet, Accept);
end;

procedure TFLDBGrid.ApplyFilter;
var
  LDataSet: TDataSet;
begin
  LDataSet := ActiveDataSet;
  if Assigned(LDataSet) and (eoFilterAutoApply in FExOptions) then
  begin
    HookFilter;
    LDataSet.Filtered := False;
    LDataSet.Filtered := not FiltersEmpty;
  end;
  if Assigned(FOnFilterChanged) then
    FOnFilterChanged(Self);
end;

procedure TFLDBGrid.ClearFilters;
var
  LIndex: Integer;
begin
  for LIndex := 0 to Columns.Count - 1 do
    if Columns[LIndex] is TFLColumn then
      TFLColumn(Columns[LIndex]).FilterValue := '';
  ApplyFilter;
end;

{ ------------------------------- layout ---------------------------------- }

const
  FL_LAYOUT = 'Layout';

function TFLDBGrid.ColumnLayoutKey(AColumn: TColumn; AIndex: Integer): string;
var
  i: Integer;
begin
  if AColumn.FieldName <> '' then
    Result := 'F_' + AColumn.FieldName
  else if AColumn.Title.Caption <> '' then
    Result := 'T_' + AColumn.Title.Caption
  else
    Result := 'C_' + IntToStr(AIndex);
  // an INI section name cannot carry '=' or brackets
  for i := 1 to Length(Result) do
    if Result[i] in ['=', '[', ']', #10, #13] then
      Result[i] := '_';
end;

procedure TFLDBGrid.SaveLayout(const AFileName: string);
var
  LIni: TIniFile;
  LFile, LKey: string;
  i: Integer;
begin
  LFile := AFileName;
  if LFile = '' then
    LFile := FLayoutFile;
  if LFile = '' then
    Exit;
  LIni := TIniFile.Create(LFile);
  try
    LIni.EraseSection(FL_LAYOUT);
    LIni.WriteInteger(FL_LAYOUT, 'Count', Columns.Count);
    for i := 0 to Columns.Count - 1 do
    begin
      LKey := ColumnLayoutKey(Columns[i], i);
      LIni.WriteString(FL_LAYOUT, 'Col' + IntToStr(i), LKey);
      LIni.WriteInteger(LKey, 'Width', Columns[i].Width);
      LIni.WriteBool(LKey, 'Visible', Columns[i].Visible);
    end;
  finally
    LIni.Free;
  end;
end;

procedure TFLDBGrid.LoadLayout(const AFileName: string);
var
  LIni: TIniFile;
  LFile, LKey: string;
  LCount, i, j: Integer;
  LColumn: TColumn;
begin
  LFile := AFileName;
  if LFile = '' then
    LFile := FLayoutFile;
  if (LFile = '') or not FileExists(LFile) then
    Exit;
  LIni := TIniFile.Create(LFile);
  try
    LCount := LIni.ReadInteger(FL_LAYOUT, 'Count', 0);
    for i := 0 to LCount - 1 do
    begin
      LKey := LIni.ReadString(FL_LAYOUT, 'Col' + IntToStr(i), '');
      if LKey = '' then
        Continue;
      LColumn := nil;
      for j := 0 to Columns.Count - 1 do
        if ColumnLayoutKey(Columns[j], j) = LKey then
        begin
          LColumn := Columns[j];
          Break;
        end;
      if LColumn = nil then
        Continue;
      LColumn.Width := LIni.ReadInteger(LKey, 'Width', LColumn.Width);
      LColumn.Visible := LIni.ReadBool(LKey, 'Visible', LColumn.Visible);
      if LColumn.Index <> i then
        LColumn.Index := i;
    end;
  finally
    LIni.Free;
  end;
end;

procedure TFLDBGrid.Loaded;
begin
  inherited Loaded;
  if (eoAutoLoad in FExOptions) and (FLayoutFile <> '') then
    LoadLayout;
end;

{ ------------------------------ sorting ---------------------------------- }

procedure TFLDBGrid.SortByColumn(AColumn: TColumn; ADescending: Boolean);
var
  LDataSet: TDataSet;
  LOrder: string;
begin
  FSortColumn := nil;
  if AColumn is TFLColumn then
    FSortColumn := TFLColumn(AColumn);
  FSortDescending := ADescending;
  Invalidate;
  if (FSortColumn = nil) or (AColumn.FieldName = '') then
    Exit;
  LDataSet := ActiveDataSet;
  if not Assigned(LDataSet) then
    Exit;
  // shortcut: in-memory order via the dataset's own SortedFields (Zeos,
  // ClientDataSet); big tables need an SQL ORDER BY in OnTitleClick instead
  if GetPropInfo(LDataSet, 'SortedFields') = nil then
    Exit;
  LOrder := AColumn.FieldName;
  if ADescending then
    LOrder := LOrder + ' DESC';
  SetStrProp(LDataSet, 'SortedFields', LOrder);
end;

procedure TFLDBGrid.DrawSortMark(aCol, aRow: Integer; const ARect: TRect);
var
  LIdx, LSize, LCx, LCy: Integer;
begin
  if not FShowSortMark or (FSortColumn = nil) then
    Exit;
  LIdx := ColumnIndexFromGridColumn(aCol);
  if (LIdx < 0) or (LIdx >= Columns.Count) or
    (Columns[LIdx] <> FSortColumn) then
    Exit;
  LSize := ARect.Bottom - ARect.Top;
  if LSize > (ARect.Right - ARect.Left) div 3 then
    LSize := (ARect.Right - ARect.Left) div 3;
  LSize := LSize div 3;
  if LSize < 3 then
    Exit;
  LCx := ARect.Right - LSize - 5;
  LCy := (ARect.Top + ARect.Bottom) div 2;
  Canvas.Brush.Color := FSortMarkColor;
  Canvas.Pen.Color := FSortMarkColor;
  if FSortDescending then
    Canvas.Polygon([Point(LCx - LSize, LCy - LSize div 2),
      Point(LCx + LSize, LCy - LSize div 2), Point(LCx, LCy + LSize)])
  else
    Canvas.Polygon([Point(LCx - LSize, LCy + LSize div 2),
      Point(LCx + LSize, LCy + LSize div 2), Point(LCx, LCy - LSize)]);
end;

{ --------------------------- filter editor ------------------------------- }

procedure TFLDBGrid.ShowFilterEditor(AColumn: TFLColumn);
begin
  if (AColumn = nil) or not Assigned(AColumn.Field) then
    Exit;
  FFilterColumn := AColumn;
  with FFilterEdit do
  begin
    Items.BeginUpdate;
    try
      Items.Assign(AColumn.FilterList);
      if Items.Count > 0 then
        Items.Insert(0, '');
    finally
      Items.EndUpdate;
    end;
    Text := AColumn.FilterValue;
  end;
  PositionFilterEdit;
  if FFilterColumn = nil then // column scrolled out of view
    Exit;
  FFilterEdit.Visible := True;
  // CanFocus ignores the form's own visibility: on a hidden form SetFocus
  // would raise. IsVisible walks up to the form and catches that.
  if FFilterEdit.CanFocus and FFilterEdit.IsVisible then
    FFilterEdit.SetFocus;
  FFilterEdit.SelStart := Length(FFilterEdit.Text);
end;

{ Glues the editor to the filter cell of FFilterColumn; hides it when the
  column is scrolled out of view. Never touches the text or the focus. }
procedure TFLDBGrid.PositionFilterEdit;
var
  LRect: TRect;
  LGridCol: Integer;
begin
  LGridCol := -1;
  if FFilterColumn <> nil then
    LGridCol := GridColumnFromColumnIndex(FFilterColumn.Index);
  LRect := Rect(0, 0, 0, 0);
  if LGridCol >= 0 then
    LRect := CellRect(LGridCol, 0);
  if (LRect.Right <= LRect.Left) or (LRect.Bottom <= LRect.Top) then
  begin
    HideFilterEdit;
    Exit;
  end;
  FFilterEdit.Left := LRect.Left + 1;
  FFilterEdit.Top := LRect.Bottom - EffectiveFilterHeight;
  FFilterEdit.Width := LRect.Right - LRect.Left - 2;
  FFilterEdit.Height := EffectiveFilterHeight;
end;

procedure TFLDBGrid.HideFilterEdit;
begin
  if FFilterEdit = nil then
    Exit;
  FFilterEdit.Visible := False;
  FFilterColumn := nil;
end;

procedure TFLDBGrid.FilterEditApply;
var
  LDataSet: TDataSet;
begin
  if FFilterColumn = nil then
    Exit;
  if FFilterColumn.FilterValue = FFilterEdit.Text then
    Exit;
  LDataSet := ActiveDataSet;
  if Assigned(LDataSet) and LDataSet.Active then
    LDataSet.CheckBrowseMode; // filtering while editing is not allowed
  FFilterColumn.FilterValue := FFilterEdit.Text;
  ApplyFilter;
  // the dataset refresh can hand the focus back to the grid a message later;
  // the watchdog checks once the current message is done
  Application.QueueAsyncCall(RestoreFilterFocus, 0);
end;

procedure TFLDBGrid.RestoreFilterFocus(Data: PtrInt);
begin
  if FFilterEdit = nil then
    Exit;
  if FFilterEdit.Visible and not FFilterEdit.Focused and
    (Screen.ActiveControl = Self) and FFilterEdit.CanFocus and
    FFilterEdit.IsVisible then
    FFilterEdit.SetFocus;
end;

procedure TFLDBGrid.FilterEditChange(Sender: TObject);
begin
  if eoAnyKeyFilter in FExOptions then
    FilterEditApply;
end;

procedure TFLDBGrid.FilterEditExit(Sender: TObject);
begin
  FilterEditApply;
  HideFilterEdit;
end;

procedure TFLDBGrid.FilterEditKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  if Key = VK_RETURN then
  begin
    FilterEditApply;
    Key := 0;
  end
  else if Key = VK_ESCAPE then
  begin
    FFilterEdit.Text := '';
    FilterEditApply;
    Key := 0;
    HideFilterEdit;
  end;
end;

end.
