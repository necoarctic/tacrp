local s = TacRP.SS

local PANEL = {}
PANEL.Pad_Right = 3
PANEL.Pad_Tall = 3

local function scroll_paint()
	return true
end

local function scroll_grip_paint( self, w, h )
	local todo = DisableClipping( true )
		surface.SetDrawColor( 255, 255, 255 )
		local width = 1
		local root = self:GetParent():GetParent()
		local w_pad = root.Pad_Right or 0
		local h_pad = root.Pad_Tall or 0
		surface.DrawRect(
			w - width - w_pad,
			h_pad,
			width,
			h - h_pad * 2
		)
		DisableClipping( todo )
		return true
	end
	
function PANEL:Init()
	self.VBar:SetWide( s(4) )
	self.VBar:SetHideButtons(true)
	self.VBar.Paint = scroll_paint
	self.VBar.btnGrip.Paint = scroll_grip_paint
end

function PANEL:PerformLayoutInternal()
	local Tall = self.pnlCanvas:GetTall()
	local Wide = self:GetWide()
	local YPos = 0

	self:Rebuild()

	self.VBar:SetUp( self:GetTall(), self.pnlCanvas:GetTall() )
	YPos = self.VBar:GetOffset()

	-- don't like the added vbar width thing
	-- if ( self.VBar.Enabled ) then Wide = Wide - self.VBar:GetWide() end

	self.pnlCanvas:SetPos( 0, YPos )
	self.pnlCanvas:SetWide( Wide )

	self:Rebuild()

	if ( Tall ~= self.pnlCanvas:GetTall() ) then
		self.VBar:SetScroll( self.VBar:GetScroll() ) -- Make sure we are not too far down!
	end
end

vgui.Register("C2_ScrollPanel", PANEL, "DScrollPanel")